-- Managed remote Rex hosts (loaded from init.lua).
-- Add new hosts here, then run: rex config check && rex config reload

rex.host({
  id = "host:01a2784e-3a2a-77ed-a700-01a014393fa5",
  label = "80-server",
  endpoints = {
    "http://10.84.4.80:7780",
  },
  icon = "server.rack",
})
