-- D4A distribution generator and response-domain oracle (not request pairing).
local threads = {}
function setup(thread)
  thread:set("worker_index", #threads + 1)
  table.insert(threads, thread)
end
function init(args)
  mode, distribution, count, seed = args[1], args[2], tonumber(args[3]), tonumber(args[4])
  assert(mode == "durable" and (distribution == "uniform" or distribution == "zipf"))
  assert(count and count >= 1 and seed and seed > 0)
  state = (seed + worker_index * 104729) % 2147483646 + 1
  mixed = args[5] == "mixed"
  logn = math.log(count + 1)
  checked, ok302, refused503, bad, maxseq = 0, 0, 0, 0, 0
  issued, rank1, top100, top1000 = 0, 0, 0, 0
end
local function random01()
  -- Park-Miller, all integer products exactly represented by binary64.
  state = (state * 48271) % 2147483647
  return state / 2147483647
end
function request()
  local k
  if distribution == "uniform" then
    k = 1 + math.floor(random01() * count)
  else
    -- Discrete Zipf exponent 1: log-uniform proposal over [1,N+1),
    -- acceptance 1/(2*k*log(1+1/k)); normalized accepted mass ~1/k.
    repeat
      k = math.min(count, math.floor(math.exp(random01() * logn)))
    until random01() <= 1 / (2 * k * math.log(1 + 1/k))
  end
  issued = issued + 1
  if k == 1 then rank1 = rank1 + 1 end
  if k <= 100 then top100 = top100 + 1 end
  if k <= 1000 then top1000 = top1000 + 1 end
  return wrk.format("GET", "/r/l" .. k)
end
function response(status, headers, body)
  checked = checked + 1
  local location, id
  for name, value in pairs(headers) do
    local key = string.lower(name)
    if key == "location" then location = value end
    if key == "x-scale-click-id" then id = value end
  end
  local rank = location and string.match(location, "^https://example%.invalid/v1/([1-9]%d*)$")
  rank = rank and tonumber(rank)
  if mixed and location == "https://example.invalid/v2/1" then rank = 1 end
  if status == 302 and rank and rank <= count then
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
  local sent, first, hundred, thousand = 0, 0, 0, 0
  for _, thread in ipairs(threads) do
    sent = sent + thread:get("issued")
    first = first + thread:get("rank1")
    hundred = hundred + thread:get("top100")
    thousand = thousand + thread:get("top1000")
    total = total + thread:get("checked")
    ok = ok + thread:get("ok302")
    refused = refused + thread:get("refused503")
    wrong = wrong + thread:get("bad")
    high = math.max(high, thread:get("maxseq"))
  end
  io.write(string.format("SCALE_D4 %d %d %d %d\n", sent, first, hundred, thousand))
  local e = summary.errors
  io.write(string.format(
    "SCALE_D2 %d %d %d %d %d %.0f %d %d %d %d %d %.6f %.3f %.3f %.3f\n",
    summary.requests, total, ok, refused, wrong, high,
    e.connect, e.read, e.write, e.status, e.timeout, summary.duration / 1000000,
    latency:percentile(50), latency:percentile(95), latency:percentile(99)))
end
