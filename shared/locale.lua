Locale = Locale or {}

local function resolvePath(source, key)
  local current = source
  for part in tostring(key or ""):gmatch("[^%.]+") do
    if type(current) ~= "table" then return nil end
    current = current[part]
  end
  return current
end

local function interpolate(text, vars)
  if type(text) ~= "string" then return tostring(text or "") end
  if type(vars) ~= "table" then return text end
  return (text:gsub("%%{([^}]+)}", function(name)
    local value = vars[name]
    if value == nil then return "%{" .. name .. "}" end
    return tostring(value)
  end))
end

function Locale:new(data)
  data = data or {}
  local instance = {
    phrases = data.phrases or {},
    fallbackLang = data.fallbackLang,
    warnOnMissing = data.warnOnMissing == true,
  }

  function instance:t(key, vars)
    local value = resolvePath(self.phrases, key)
    if value == nil then
      return tostring(key or "")
    end
    return interpolate(value, vars)
  end

  return instance
end
