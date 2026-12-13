-- D2 fixed-key response oracle; no per-response allocation of ID history.
local threads = {}
function setup(thread)
  table.insert(threads, thread)
end
function init(args)
  mode, expected = args[1], args[2]
  assert(mode == "off" or mode == "async" or mode == "durable")
  assert(expected)
  checked, ok302, refused503, bad, maxseq = 0, 0, 0, 0, 0
end
function response(status, headers, body)
  checked = checked + 1
  local location, id
  for name, value in pairs(headers) do
    local key = string.lower(name)
    if key == "location" then location = value end
    if key == "x-scale-click-id" then id = value end
  end
  if status == 302 and location == expected then
    if mode == "off" and id == nil then
      ok302 = ok302 + 1
      return
    elseif mode ~= "off" and id then
      local seq = string.match(id, "^1:([1-9]%d*)$")
      if seq then
        local n = tonumber(seq)
        if n and n <= 9007199254740991 then
          maxseq = math.max(maxseq, n)
          ok302 = ok302 + 1
          return
        end
      end
    end
  elseif status == 503 and mode ~= "off" and location == nil and id == nil then
    refused503 = refused503 + 1
    return
  end
  bad = bad + 1
end
function done(summary, latency, requests)
  local total, ok, refused, wrong, high = 0, 0, 0, 0, 0
  for _, thread in ipairs(threads) do
    total = total + thread:get("checked")
    ok = ok + thread:get("ok302")
    refused = refused + thread:get("refused503")
    wrong = wrong + thread:get("bad")
    high = math.max(high, thread:get("maxseq"))
  end
  local e = summary.errors
  io.write(string.format(
    "SCALE_D2 %d %d %d %d %d %.0f %d %d %d %d %d %.6f %.3f %.3f %.3f\n",
    summary.requests, total, ok, refused, wrong, high,
    e.connect, e.read, e.write, e.status, e.timeout, summary.duration / 1000000,
    latency:percentile(50), latency:percentile(95), latency:percentile(99)))
end
