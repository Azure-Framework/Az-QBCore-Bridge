local callbacks = {}
local runtimePermissions = {}
local playerMethods = {}
local playerFields = {}
local useableItems = {}
local QBCore = {
  Players = {},
  Shared = {},
  Functions = {},
  Commands = {},
  Config = {},
}

local function dbg(...)

end

local function bridge()
  dbg("bridge() called")
  return exports["Az-Framework"]
end

local function clone(value, seen)
  dbg("clone() called", type(value))

  if type(value) ~= "table" then
    return value
  end

  seen = seen or {}

  if seen[value] then
    dbg("clone() returning cached table")
    return seen[value]
  end

  local out = {}
  seen[value] = out

  for k, v in pairs(value) do
    out[clone(k, seen)] = clone(v, seen)
  end

  return out
end

local function currentSnapshot(src)
  dbg("currentSnapshot()", src)

  local snapshot = bridge():GetBridgePlayerSnapshot(tonumber(src) or 0)

  dbg("currentSnapshot() result", snapshot and "FOUND" or "NIL")

  return snapshot
end

local function buildJob(snapshot)
  dbg("buildJob()")

  local info = snapshot.jobInfo or {}

  local data = {
    name = tostring(info.name or snapshot.job or "unemployed"),
    label = tostring(info.label or info.name or snapshot.job or "Unemployed"),
    payment = tonumber(info.payment) or 0,
    onduty = info.onduty == true,
    isboss = info.isboss == true,
    grade = {
      name = tostring(info.rankName or "Member"),
      level = tonumber(info.rank) or 0,
    },
  }

  dbg("buildJob() complete", json.encode(data))

  return data
end

local function buildPlayerData(snapshot)
  dbg("buildPlayerData()")

  if not snapshot then
    dbg("buildPlayerData() snapshot nil")
    return nil
  end

  local data = {
    source = snapshot.source,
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
    job = buildJob(snapshot),
    gang = {
      name = "none",
      label = "No Gang",
      isboss = false,
      grade = { name = "none", level = 0 },
    },
    metadata = clone(snapshot.metadata or {}),
  }

  dbg("buildPlayerData() complete for", data.name)

  return data
end

local function pushPlayerData(src)
  dbg("pushPlayerData()", src)

  local player = QBCore.Functions.GetPlayer(src)

  if not player then
    dbg("pushPlayerData() player nil")
    return
  end

  TriggerClientEvent("QBCore:Player:SetPlayerData", src, clone(player.PlayerData))

  dbg("pushPlayerData() sent")
end

local function getPlayerItem(src, item)
  dbg("getPlayerItem()", src, item)

  local result = bridge():GetBridgeItem(src, item)

  if result ~= nil then
    dbg("getPlayerItem() found direct item")
    return result
  end

  local count = tonumber(bridge():GetBridgeItemCount(src, item)) or 0

  dbg("getPlayerItem() count", count)

  if count <= 0 then
    return nil
  end

  return {
    name = tostring(item),
    amount = count,
    count = count,
  }
end

local function createPlayer(src)
  dbg("createPlayer()", src)

  local snapshot = currentSnapshot(src)

  if not snapshot then
    dbg("createPlayer() snapshot nil")
    QBCore.Players[src] = nil
    return nil
  end

  local player = {
    Functions = {},
    PlayerData = buildPlayerData(snapshot),
  }

  for key, value in pairs(playerFields[src] or {}) do
    player[key] = value
  end

  dbg("createPlayer() built player", player.PlayerData.name)

  function player.Functions.UpdatePlayerData()
    dbg("UpdatePlayerData()", src)

    local refreshed = currentSnapshot(src)

    if refreshed then
      player.PlayerData = buildPlayerData(refreshed)
      QBCore.Players[src] = player
      pushPlayerData(src)

      dbg("UpdatePlayerData() success")

      return true
    end

    dbg("UpdatePlayerData() failed")

    return false
  end

  function player.Functions.SetJob(job, grade)
    dbg("SetJob()", src, job, grade)

    local ok = bridge():SetPlayerJob(src, job, grade)

    dbg("SetJob() bridge result", tostring(ok))

    if ok then
      player.Functions.UpdatePlayerData()

      TriggerClientEvent("QBCore:Client:OnJobUpdate", src, clone(player.PlayerData.job))
      TriggerEvent("QBCore:Server:OnJobUpdate", src, clone(player.PlayerData.job))

      dbg("SetJob() events triggered")
    end

    return ok == true
  end

  function player.Functions.SetJobDuty(onDuty)
    dbg("SetJobDuty()", src, tostring(onDuty))

    player.PlayerData.job.onduty = onDuty == true

    pushPlayerData(src)

    TriggerClientEvent("QBCore:Client:SetDuty", src, player.PlayerData.job.onduty)

    return true
  end

  function player.Functions.Notify(text, ntype, length)
    dbg("Notify()", src, text, ntype, length)

    return bridge():BridgeNotify(src, text, ntype, length)
  end

  function player.Functions.AddMoney(account, amount, reason)
    dbg("AddMoney()", src, account, amount, reason)

    local ok = bridge():AddBridgeMoney(src, account, amount, reason)

    dbg("AddMoney() result", tostring(ok))

    if ok then
      player.Functions.UpdatePlayerData()
    end

    return ok == true
  end

  function player.Functions.RemoveMoney(account, amount, reason)
    dbg("RemoveMoney()", src, account, amount, reason)

    local ok = bridge():RemoveBridgeMoney(src, account, amount, reason)

    dbg("RemoveMoney() result", tostring(ok))

    if ok then
      player.Functions.UpdatePlayerData()
    end

    return ok == true
  end

  function player.Functions.SetMoney(account, amount, reason)
    dbg("SetMoney()", src, account, amount, reason)

    local ok = bridge():SetBridgeMoney(src, account, amount, reason)

    dbg("SetMoney() result", tostring(ok))

    if ok then
      player.Functions.UpdatePlayerData()
    end

    return ok == true
  end

  function player.Functions.GetMoney(account)
    dbg("GetMoney()", src, account)

    local money = tonumber(bridge():GetBridgeMoney(src, account)) or 0

    dbg("GetMoney() result", money)

    return money
  end

  function player.Functions.HasItem(item, amount)
    dbg("HasItem()", src, item, amount)

    local result = bridge():HasBridgeItem(src, item, amount) == true

    dbg("HasItem() result", tostring(result))

    return result
  end

  function player.Functions.GetItemByName(item)
    dbg("GetItemByName()", src, item)
    return getPlayerItem(src, item)
  end

  function player.Functions.AddItem(item, amount, slot, metadata)
    dbg("AddItem()", src, item, amount, slot)

    local result = bridge():AddBridgeItem(src, item, amount, metadata, slot) == true

    dbg("AddItem() result", tostring(result))

    return result
  end

  function player.Functions.RemoveItem(item, amount, slot, metadata)
    dbg("RemoveItem()", src, item, amount, slot)

    local result = bridge():RemoveBridgeItem(src, item, amount, metadata, slot) == true

    dbg("RemoveItem() result", tostring(result))

    return result
  end

  function player.Functions.SetMetaData(key, value)
    dbg("SetMetaData()", src, key)

    local ok = bridge():SetBridgeMetadata(src, key, value)

    dbg("SetMetaData() result", tostring(ok))

    if ok then
      player.PlayerData.metadata[tostring(key)] = value
      pushPlayerData(src)
    end

    return ok == true
  end

  function player.Functions.GetMetaData(key)
    dbg("GetMetaData()", src, key)

    local value = bridge():GetBridgeMetadata(src, key)

    dbg("GetMetaData() result", tostring(value))

    return value
  end

  function player.Functions.SetPlayerData(key, value)
    dbg("SetPlayerData()", src, key)

    key = tostring(key or "")

    if key == "job" and type(value) == "table" then
      return player.Functions.SetJob(value.name or value.id or "unemployed", value.grade and value.grade.level or 0)
    end

    return player.Functions.SetMetaData(key, value)
  end

  function player.Functions.GetName()
    dbg("GetName()", src)
    return tostring(player.PlayerData.name or "")
  end

  function player.Functions.Save()
    dbg("Save()", src)
    return true
  end

  function player.Functions.Logout()
    dbg("Logout()", src)
    return false
  end

  for methodName, method in pairs(playerMethods[src] or {}) do
    if type(method) == "function" then
      player.Functions[methodName] = method
    end
  end

  QBCore.Players[src] = player

  dbg("createPlayer() completed", src)

  return player
end




function QBCore.Functions.GetPlayer(src)
  src = tonumber(src) or tonumber(source) or 0

  if src <= 0 then
    return nil
  end

  local cached = QBCore.Players[src]
  if cached then
    local refreshed = currentSnapshot(src)
    if refreshed then
      cached.PlayerData = buildPlayerData(refreshed)
    end
    return cached
  end

  return createPlayer(src)
end

function QBCore.Functions.GetQBPlayers()
  local players = {}

  for _, id in ipairs(GetPlayers()) do
    local src = tonumber(id)
    if src then
      local player = QBCore.Functions.GetPlayer(src)
      if player then
        players[src] = player
      end
    end
  end

  return players
end

function QBCore.Functions.GetPlayers()
  local players = {}

  for _, id in ipairs(GetPlayers()) do
    players[#players + 1] = tonumber(id)
  end

  return players
end

function QBCore.Functions.GetPlayerByCitizenId(citizenid)
  citizenid = tostring(citizenid or "")

  if citizenid == "" then
    return nil
  end

  for _, id in ipairs(GetPlayers()) do
    local src = tonumber(id)
    local player = src and QBCore.Functions.GetPlayer(src) or nil
    if player and tostring(player.PlayerData.citizenid or "") == citizenid then
      return player
    end
  end

  return nil
end

function QBCore.Functions.HasItem(src, item, amount)
  src = tonumber(src) or 0
  amount = math.max(1, math.floor(tonumber(amount) or 1))

  if src <= 0 or not item then
    return false
  end

  local player = QBCore.Functions.GetPlayer(src)
  if player and player.Functions and player.Functions.HasItem then
    return player.Functions.HasItem(item, amount)
  end

  return bridge():HasBridgeItem(src, item, amount) == true
end

function QBCore.Functions.Notify(src, text, ntype, length)
  src = tonumber(src) or 0
  if src <= 0 then return false end
  return bridge():BridgeNotify(src, text, ntype, length)
end

function QBCore.Functions.AddPlayerMethod(src, methodName, handler)
  src = tonumber(src) or 0
  methodName = tostring(methodName or "")
  if src <= 0 or methodName == "" or type(handler) ~= "function" then return false end

  playerMethods[src] = playerMethods[src] or {}
  playerMethods[src][methodName] = handler

  local player = QBCore.Players[src]
  if player and player.Functions then
    player.Functions[methodName] = handler
  end

  return true
end

function QBCore.Functions.AddPlayerField(src, fieldName, value)
  src = tonumber(src) or 0
  fieldName = tostring(fieldName or "")
  if src <= 0 or fieldName == "" then return false end

  playerFields[src] = playerFields[src] or {}
  playerFields[src][fieldName] = value

  local player = QBCore.Players[src]
  if player then player[fieldName] = value end

  return true
end

function QBCore.Functions.CreateUseableItem(itemName, cb)
  itemName = tostring(itemName or ""):lower()
  if itemName == "" or type(cb) ~= "function" then return false end
  useableItems[itemName] = cb
  return true
end

function QBCore.Functions.CanUseItem(itemName)
  return useableItems[tostring(itemName or ""):lower()]
end

function QBCore.Functions.UseItem(src, item)
  src = tonumber(src) or 0
  local itemName = type(item) == "table" and item.name or item
  local cb = QBCore.Functions.CanUseItem(itemName)
  if src <= 0 or type(cb) ~= "function" then return false end
  cb(src, item)
  return true
end

function QBCore.Functions.GetDutyCount(jobName)
  jobName = tostring(jobName or ""):lower()
  local count = 0
  for _, player in pairs(QBCore.Functions.GetQBPlayers()) do
    local job = player.PlayerData and player.PlayerData.job or {}
    if tostring(job.name or ""):lower() == jobName and job.onduty == true then
      count = count + 1
    end
  end
  return count
end

local function filteredCore(filters)
  dbg("filteredCore()/GetCoreObject export: start", type(filters))

  if type(filters) ~= "table" then
    dbg("filteredCore()/GetCoreObject export: returning full QBCore object")
    return QBCore
  end

  local filtered = {}
  for _, key in ipairs(filters) do
    if QBCore[key] ~= nil then
      filtered[key] = QBCore[key]
    end
  end

  dbg("filteredCore()/GetCoreObject export: returning filtered object")
  return filtered
end





local function normalizePermission(permission)
  return tostring(permission or ''):lower()
end

local function getLicenseIdentifier(src)
  for _, identifier in ipairs(GetPlayerIdentifiers(src)) do
    if identifier:sub(1, 8) == 'license:' then
      return identifier
    end
  end

  return nil
end

function QBCore.Functions.AddPermission(src, permission)
  src = tonumber(src) or 0
  permission = normalizePermission(permission)

  dbg('AddPermission()', src, permission)

  if src <= 0 or permission == '' then
    return false
  end

  runtimePermissions[src] = runtimePermissions[src] or {}
  runtimePermissions[src][permission] = true

  local license = getLicenseIdentifier(src)

  if license then
    ExecuteCommand(('add_principal identifier.%s qbcore.%s'):format(license, permission))
  end

  return true
end

function QBCore.Functions.RemovePermission(src, permission)
  src = tonumber(src) or 0
  permission = normalizePermission(permission)

  dbg('RemovePermission()', src, permission)

  if src <= 0 or permission == '' then
    return false
  end

  if runtimePermissions[src] then
    runtimePermissions[src][permission] = nil
  end

  local license = getLicenseIdentifier(src)

  if license then
    ExecuteCommand(('remove_principal identifier.%s qbcore.%s'):format(license, permission))
  end

  return true
end

function QBCore.Functions.HasPermission(src, permission)
  src = tonumber(src) or 0

  if src <= 0 then
    return false
  end

  if type(permission) == 'table' then
    for _, perm in pairs(permission) do
      if QBCore.Functions.HasPermission(src, perm) then
        return true
      end
    end

    return false
  end

  permission = normalizePermission(permission)

  if permission == '' then
    return false
  end

  if runtimePermissions[src] and runtimePermissions[src][permission] then
    return true
  end

  return IsPlayerAceAllowed(src, permission) or IsPlayerAceAllowed(src, 'qbcore.' .. permission)
end

function QBCore.Functions.GetPermission(src)
  src = tonumber(src) or 0

  dbg('GetPermission()', src)

  local permissions = {}

  if src <= 0 then
    return permissions
  end

  for permission in pairs(runtimePermissions[src] or {}) do
    permissions[#permissions + 1] = permission
  end

  return permissions
end

function QBCore.Functions.CreateCallback(name, cb)
  local callbackName = tostring(name or "")

  dbg("Registering callback", callbackName)

  callbacks[callbackName] = cb

  dbg("Callback registered", callbackName)
end

QBCore.Functions.CreateCallback = QBCore.Functions.CreateCallback

RegisterNetEvent("QBCore:Server:TriggerCallback", function(name, requestId, ...)
  local src = source
  local callbackName = tostring(name or "")

  dbg("QBCore:Server:TriggerCallback fired")
  dbg("Source", src)
  dbg("Callback", callbackName)
  dbg("Request ID", requestId)

  local args = { ... }

  dbg("Argument Count", #args)

  for i = 1, #args do
    dbg(("Arg #%s"):format(i), tostring(args[i]))
  end

  local callback = callbacks[callbackName]

  dbg("Callback Exists", type(callback) == "function")

  if type(callback) ~= "function" then
    dbg("ERROR Missing callback", callbackName)

    TriggerClientEvent("QBCore:Client:TriggerCallback", src, requestId, nil)

    dbg("Sent nil callback response")

    return
  end

  dbg("Executing callback", callbackName)

  callback(src, function(...)
    local responseArgs = { ... }

    dbg("Callback returned", callbackName)
    dbg("Return Count", #responseArgs)

    for i = 1, #responseArgs do
      dbg(("Return Arg #%s"):format(i), tostring(responseArgs[i]))
    end

    TriggerClientEvent(
      "QBCore:Client:TriggerCallback",
      src,
      requestId,
      table.unpack(responseArgs)
    )

    dbg("Callback response sent")

  end, ...)
end)

function QBCore.Functions.TriggerClientCallback(name, src, cb, ...)
  src = tonumber(src) or 0
  if src <= 0 or type(cb) ~= "function" then return false end

  local requestId = ("%s:%s:%s"):format(tostring(src), tostring(GetGameTimer()), tostring(math.random(100000, 999999)))
  callbacks[requestId] = cb
  TriggerClientEvent("QBCore:Client:TriggerClientCallback", src, tostring(name or ""), requestId, ...)

  SetTimeout(10000, function()
    callbacks[requestId] = nil
  end)
  return true
end

RegisterNetEvent("QBCore:Server:TriggerClientCallback", function(requestId, ...)
  local callback = callbacks[tostring(requestId or "")]
  callbacks[tostring(requestId or "")] = nil
  if type(callback) == "function" then
    callback(...)
  end
end)

RegisterNetEvent("QBCore:Server:SetMetaData", function(key, value)
  dbg("QBCore:Server:SetMetaData", source, key)

  bridge():SetBridgeMetadata(source, key, value)

  pushPlayerData(source)
end)

RegisterNetEvent("QBCore:ToggleDuty", function()
  dbg("QBCore:ToggleDuty", source)

  local player = QBCore.Functions.GetPlayer(source)

  if not player then
    dbg("ToggleDuty player nil")
    return
  end

  player.Functions.SetJobDuty(not player.PlayerData.job.onduty)
end)

local function emitPlayerLoaded(src)
  dbg("emitPlayerLoaded()", src)

  local player = QBCore.Functions.GetPlayer(src)

  if not player then
    dbg("emitPlayerLoaded() player nil")
    return
  end

  TriggerClientEvent("QBCore:Player:SetPlayerData", src, clone(player.PlayerData))
  TriggerClientEvent("QBCore:Client:OnPlayerLoaded", src)
  TriggerEvent("QBCore:Server:OnPlayerLoaded", src, clone(player.PlayerData))

  dbg("emitPlayerLoaded() complete")
end

AddEventHandler("playerJoining", function()
  local src = source

  dbg("playerJoining", src)

  SetTimeout(2500, function()
    dbg("playerJoining timeout", src)

    if GetPlayerPing(src) > 0 then
      emitPlayerLoaded(src)
    else
      dbg("playerJoining ping invalid")
    end
  end)
end)

RegisterNetEvent("az-fw-money:selectCharacter", function()
  local src = source

  dbg("az-fw-money:selectCharacter", src)

  SetTimeout(750, function()
    dbg("selectCharacter timeout", src)

    if GetPlayerPing(src) > 0 then
      emitPlayerLoaded(src)
    else
      dbg("selectCharacter ping invalid")
    end
  end)
end)

AddEventHandler("Az-Framework:jobChanged", function(changedSrc)
  dbg("Az-Framework:jobChanged", changedSrc)

  local src = tonumber(changedSrc) or tonumber(source)

  if not src or src <= 0 then
    dbg("jobChanged invalid src")
    return
  end

  local player = QBCore.Functions.GetPlayer(src)

  if not player then
    dbg("jobChanged player nil")
    return
  end

  TriggerClientEvent("QBCore:Client:OnJobUpdate", src, clone(player.PlayerData.job))
  TriggerClientEvent("QBCore:Player:SetPlayerData", src, clone(player.PlayerData))
  TriggerEvent("QBCore:Server:OnJobUpdate", src, clone(player.PlayerData.job))

  dbg("jobChanged events fired")
end)

AddEventHandler("playerDropped", function()
  dbg("playerDropped", source)

  runtimePermissions[source] = nil
  playerMethods[source] = nil
  playerFields[source] = nil
  QBCore.Players[source] = nil

  TriggerEvent("QBCore:Server:OnPlayerUnload", source)

  dbg("playerDropped cleanup complete")
end)

exports("GetCoreObject", filteredCore)
exports("GetQBObject", filteredCore)
exports("GetPlayer", QBCore.Functions.GetPlayer)
exports("GetQBPlayers", QBCore.Functions.GetQBPlayers)
exports("GetPlayers", QBCore.Functions.GetPlayers)
exports("GetPlayerByCitizenId", QBCore.Functions.GetPlayerByCitizenId)
exports("CreateCallback", QBCore.Functions.CreateCallback)
exports("HasItem", QBCore.Functions.HasItem)
exports("CreateUseableItem", QBCore.Functions.CreateUseableItem)
exports("CanUseItem", QBCore.Functions.CanUseItem)
