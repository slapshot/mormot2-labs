// Small independent TypeScript consumer of Lab 13's public HTTP/JSON v1 contract.
// Node >=22.6 runs erasable types (flag required before 22.18); no npm/tsx.
// Loopback is hard-coded: this lab is NOT a generic URL fetcher.

declare const process: {
  argv: string[];
  exitCode: number;
};

type Liveness = "unknown" | "alive" | "late" | "offline";
type FunctionalHealth = "unknown" | "healthy" | "degraded" | "failed";
type AdminMode = "enabled" | "maintenance" | "paused";

type AssetHealth = Readonly<{
  assetId: string;
  liveness: Liveness;
  functionalHealth: FunctionalHealth;
  adminMode: AdminMode;
  lastObservedAtMs: number;
}>;

type ServiceHealth = Readonly<{
  status: "ok";
  service: "lab-service";
  apiVersion: "1";
}>;

type ErrorEnvelope = Readonly<{
  error: Readonly<{
    code: string;
    message: string;
  }>;
}>;

const livenessValues: ReadonlySet<string> =
  new Set(["unknown", "alive", "late", "offline"]);
const healthValues: ReadonlySet<string> =
  new Set(["unknown", "healthy", "degraded", "failed"]);
const adminValues: ReadonlySet<string> =
  new Set(["enabled", "maintenance", "paused"]);

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

function keysMatch(value: Record<string, unknown>, expected: string[]): boolean {
  const got = Object.keys(value);
  return got.length === expected.length && expected.every((key) => key in value);
}

function isService(value: unknown): value is ServiceHealth {
  return isRecord(value)
    && keysMatch(value, ["status", "service", "apiVersion"])
    && value.status === "ok"
    && value.service === "lab-service"
    && value.apiVersion === "1";
}

function isAsset(value: unknown, requestedId: string): value is AssetHealth {
  return isRecord(value)
    && keysMatch(value, [
      "assetId", "liveness", "functionalHealth", "adminMode", "lastObservedAtMs",
    ])
    && value.assetId === requestedId
    && typeof value.liveness === "string"
    && livenessValues.has(value.liveness)
    && typeof value.functionalHealth === "string"
    && healthValues.has(value.functionalHealth)
    && typeof value.adminMode === "string"
    && adminValues.has(value.adminMode)
    && typeof value.lastObservedAtMs === "number"
    && Number.isSafeInteger(value.lastObservedAtMs)
    && value.lastObservedAtMs > 0;
}

function isErrorEnvelope(value: unknown): value is ErrorEnvelope {
  return isRecord(value)
    && keysMatch(value, ["error"])
    && isRecord(value.error)
    && keysMatch(value.error, ["code", "message"])
    && typeof value.error.code === "string"
    && value.error.code.length > 0
    && typeof value.error.message === "string"
    && value.error.message.length > 0;
}

async function run(args: string[]): Promise<number> {
  if (args.length < 2 || args.length > 3 ||
      !/^[0-9]+$/.test(args[0] ?? "")) {
    console.log("Usage: node client.mts <port 1024..65535> service | asset <id>");
    return 2;
  }
  const port = Number(args[0]);
  if (!Number.isSafeInteger(port) || port < 1024 || port > 65535) {
    console.log("Usage: node client.mts <port 1024..65535> service | asset <id>");
    return 2;
  }
  const mode = args[1];
  let path: string;
  let id = "";
  if (mode === "service" && args.length === 2) {
    path = "/api/v1/health";
  } else if (mode === "asset" && args.length === 3) {
    id = args[2] ?? "";
    // Path encoding is transport safety, not the server's domain validation.
    if (id.length === 0 || id.length > 128 || /[/\\?#%]/.test(id)) {
      console.log("Usage: node client.mts <port 1024..65535> service | asset <id>");
      return 2;
    }
    path = "/api/v1/assets/" + encodeURIComponent(id) + "/health";
  } else {
    console.log("Usage: node client.mts <port 1024..65535> service | asset <id>");
    return 2;
  }

  let response: Response;
  let payload: unknown;
  try {
    response = await fetch("http://127.0.0.1:" + port + path, {
      method: "GET",
      redirect: "error",
      cache: "no-store",
      signal: AbortSignal.timeout(2000),
    });
    payload = await response.json() as unknown;
  } catch {
    console.log("ERROR,TYPESCRIPT,transport_or_parser");
    return 5;
  }

  if (!response.ok) {
    const code = isErrorEnvelope(payload) ? payload.error.code : "invalid_error";
    console.log(["ERROR", "TYPESCRIPT", response.status, code].join(","));
    return 4;
  }

  if (mode === "service") {
    if (!isService(payload)) {
      console.log("ERROR,TYPESCRIPT,invalid_service_contract");
      return 5;
    }
    console.log(["CLIENT", "TYPESCRIPT", "service", payload.status,
      payload.service, payload.apiVersion].join(","));
    return 0;
  }

  if (!isAsset(payload, id)) {
    console.log("ERROR,TYPESCRIPT,invalid_asset_contract");
    return 5;
  }
  console.log(["CLIENT", "TYPESCRIPT", "asset", payload.assetId,
    payload.liveness, payload.functionalHealth, payload.adminMode,
    payload.lastObservedAtMs].join(","));
  return 0;
}

process.exitCode = await run(process.argv.slice(2));
