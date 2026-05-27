local callbacks = {}
local nextRequestId = 0

local QBCore = {
  PlayerData = {},
  Shared = {},
  Functions = {},
  Config = {},
}

local function clone(value, seen)
  if type(value) ~= "table" then return value end
  seen = seen or {}
  if seen[value] then return seen[value] end

  local out = {}
  seen[value] = out
  for k, v in pairs(value) do
    out[clone(k, seen)] = clone(v, seen)
  end
  return out
end

local function bridgeSnapshot()
  return exports["Az-Framework"]:GetBridgeClientSnapshot()
end

local function refreshPlayerData()
  local snapshot = bridgeSnapshot()
  if type(snapshot) ~= "table" then return QBCore.PlayerData end

  local job = snapshot.jobInfo or {}
  QBCore.PlayerData = {
    source = tonumber(snapshot.source) or GetPlayerServerId(PlayerId()),
    citizenid = tostring(snapshot.citizenid or snapshot.charid or ""),
    license = tostring(snapshot.identifier or ""),
    name = tostring(snapshot.name or ""),
    money = clone(snapshot.money or { cash = 0, bank = 0, crypto = 0 }),
    charinfo = {
      firstname = tostring(snapshot.firstname or ""),
      lastname = tostring(snapshot.lastname or ""),
      birthdate = tostring(snapshot.birthdate or ""),
      gender = tostring(snapshot.gender or ""),
      nationality = tostring(snapshot.nationality or ""),
    },
    job = {
      name = tostring(job.name or snapshot.job or "unemployed"),
      label = tostring(job.label or job.name or snapshot.job or "Unemployed"),
      onduty = job.onduty == true,
      isboss = job.isboss == true,
      grade = {
        name = tostring(job.rankName or "Member"),
        level = tonumber(job.rank) or 0,
      },
    },
    metadata = clone(snapshot.metadata or {}),
  }

  return QBCore.PlayerData
end

local function filteredCore(filters)
  if type(filters) ~= "table" then return QBCore end
  local out = {}
  for _, key in ipairs(filters) do
    if QBCore[key] ~= nil then
      out[key] = QBCore[key]
    end
  end
  return out
end

QBCore.Shared.Items = setmetatable({}, {
  __index = function(_, itemName)
    if GetResourceState("Az-Inventory") == "started" then
      local ok, result = pcall(function()
        return exports["Az-Inventory"]:Items(itemName)
      end)
      if ok and result then return result end
    end
    return {
      name = tostring(itemName),
      label = tostring(itemName),
      weight = 0,
      type = "item",
      unique = false,
      useable = false,
      shouldClose = true,
    }
  end,
})

QBCore.Shared.Jobs = setmetatable({}, {
  __index = function(_, jobName)
    local snapshot = exports["Az-Framework"]:GetBridgeClientSnapshot()
    local currentJob = snapshot and snapshot.jobInfo or {}
    if tostring(currentJob.name or ""):lower() == tostring(jobName or ""):lower() then
      return {
        label = tostring(currentJob.label or currentJob.name or jobName),
        defaultDuty = currentJob.onduty ~= false,
        offDutyPay = false,
        grades = {
          ["0"] = { name = tostring(currentJob.rankName or "member"), payment = 0 },
        },
      }
    end
    return nil
  end,
})

function QBCore.Functions.GetPlayerData(cb)
  local data = refreshPlayerData()
  if type(cb) == "function" then
    cb(clone(data))
  end
  return clone(data)
end

function QBCore.Functions.TriggerCallback(name, cb, ...)
  nextRequestId = nextRequestId + 1
  local requestId = nextRequestId
  callbacks[requestId] = cb
  TriggerServerEvent("QBCore:Server:TriggerCallback", name, requestId, ...)
end

function QBCore.Functions.Notify(text, ntype, length)
  TriggerEvent("QBCore:Notify", text, ntype, length)
end

function QBCore.Functions.RequestAnimDict(animDict)
  animDict = tostring(animDict or "")
  if animDict == "" then return false end
  RequestAnimDict(animDict)
  local timeout = GetGameTimer() + 5000
  while not HasAnimDictLoaded(animDict) and GetGameTimer() < timeout do
    Wait(10)
  end
  return HasAnimDictLoaded(animDict)
end

function QBCore.Functions.GetPlayers()
  return GetActivePlayers()
end

function QBCore.Functions.GetClosestPlayer(coords)
  coords = coords or GetEntityCoords(PlayerPedId())
  local closestPlayer, closestDistance = -1, -1
  for _, player in ipairs(GetActivePlayers()) do
    if player ~= PlayerId() then
      local ped = GetPlayerPed(player)
      local dist = #(coords - GetEntityCoords(ped))
      if closestDistance == -1 or dist < closestDistance then
        closestPlayer = player
        closestDistance = dist
      end
    end
  end
  return closestPlayer, closestDistance
end

function QBCore.Functions.GetClosestVehicle(coords)
  coords = coords or GetEntityCoords(PlayerPedId())
  local vehicles = GetGamePool and GetGamePool("CVehicle") or {}
  local closestVehicle, closestDistance = 0, -1
  for _, vehicle in ipairs(vehicles) do
    local dist = #(coords - GetEntityCoords(vehicle))
    if closestDistance == -1 or dist < closestDistance then
      closestVehicle = vehicle
      closestDistance = dist
    end
  end
  return closestVehicle, closestDistance
end

function QBCore.Functions.HasItem(item, amount)
  amount = math.max(1, math.floor(tonumber(amount) or 1))
  if GetResourceState("Az-Inventory") == "started" then
    local ok, count = pcall(function()
      return exports["Az-Inventory"]:GetItemCount(item)
    end)
    if ok then
      return (tonumber(count) or 0) >= amount
    end
  end
  return false
end

function QBCore.Functions.CreateClientCallback(name, cb)
  callbacks[tostring(name or "")] = cb
end

RegisterNetEvent("QBCore:Client:TriggerCallback", function(requestId, ...)
  local cb = callbacks[tonumber(requestId)]
  if cb ~= nil then callbacks[tonumber(requestId)] = nil end
  if type(cb) == "function" then cb(...) end
end)

RegisterNetEvent("QBCore:Client:TriggerClientCallback", function(name, requestId, ...)
  local cb = callbacks[tostring(name or "")]
  if type(cb) ~= "function" then
    TriggerServerEvent("QBCore:Server:TriggerClientCallback", requestId, nil)
    return
  end

  cb(function(...)
    TriggerServerEvent("QBCore:Server:TriggerClientCallback", requestId, ...)
  end, ...)
end)

RegisterNetEvent("QBCore:Notify", function(text, ntype, length)
  TriggerEvent("ox_lib:notify", {
    title = "Notification",
    description = type(text) == "table" and tostring(text.text or text.caption or "") or tostring(text or ""),
    type = tostring(ntype or "inform"),
    duration = tonumber(length) or 5000,
  })
end)

RegisterNetEvent("QBCore:Player:SetPlayerData", function(playerData)
  if type(playerData) == "table" then
    QBCore.PlayerData = clone(playerData)
  else
    refreshPlayerData()
  end
end)

RegisterNetEvent("Az-Framework:Bridge:Snapshot", refreshPlayerData)
RegisterNetEvent("Az-Framework:Bridge:MetadataUpdated", refreshPlayerData)
RegisterNetEvent("hud:setDepartment", refreshPlayerData)
RegisterNetEvent("updateCashHUD", refreshPlayerData)

AddEventHandler("onClientResourceStart", function(resourceName)
  if resourceName ~= GetCurrentResourceName() then return end
  SetTimeout(500, refreshPlayerData)
end)

exports("GetCoreObject", filteredCore)
exports("GetQBObject", filteredCore)
exports("GetPlayerData", QBCore.Functions.GetPlayerData)
