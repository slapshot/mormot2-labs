-- wrk closed-loop fixed endpoint oracle. One expected response per trial.
local threads = {}

function setup(thread)
  table.insert(threads, thread)
end

function init(args)
  expected_status = tonumber(args[1])
  expected_value = args[2]
  checked = 0
  incorrect = 0
  assert(expected_status == 200 or expected_status == 302)
  assert(expected_value)
end

function response(status, headers, body)
  checked = checked + 1
  local value = body
  if expected_status == 302 then
    value = nil
    for name, header in pairs(headers) do
      if string.lower(name) == "location" then value = header end
    end
  end
  -- This oracle is restricted to the single mutable fixture l1.
  if status ~= expected_status or
      (value ~= expected_value and value ~= "https://example.invalid/changed") then
    incorrect = incorrect + 1
  end
end

function done(summary, latency, requests)
  local total, bad = 0, 0
  for _, thread in ipairs(threads) do
    total = total + thread:get("checked")
    bad = bad + thread:get("incorrect")
  end
  local e = summary.errors
  io.write(string.format(
    "SCALE_RESULT %d %d %d %d %d %d %d %d %.3f %.3f %.3f %.3f\n",
    summary.requests, total, bad, e.connect, e.read, e.write,
    e.status, e.timeout, summary.duration / 1000000,
    latency:percentile(50), latency:percentile(95), latency:percentile(99)))
end
