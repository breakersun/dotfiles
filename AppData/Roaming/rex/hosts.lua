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

rex.host({
  id = "host:01a296ae-8bb0-71d0-a452-97bb091ba208",
  label = "ci-runner-01",
  endpoints = {
    "ssh://ci-runner-01",
  },
})

rex.host({
  id = "host:01a278d6-ac0d-7929-aa9f-4690b49afcd3",
  label = "tcode-01",
  endpoints = {
    "ssh://tcode-01",
  },
  icon = "server.rack",
})

rex.host({
  id = "host:01a22138-0765-7ac3-bb9d-741b70e1a004",
  label = "tencent-cloud",
  endpoints = {
    "ssh://tencent-gmail",
  },
  icon = "server.rack",
})

rex.host({
  id = "host:01a2450b-baeb-715f-a29a-1e3a63bb6ec9",
  label = "wsl",
  endpoints = {
    "ssh://wsl",
  },
  icon = "macbook",
})
