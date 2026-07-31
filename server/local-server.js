import http from "node:http";
import path from "node:path";
import { fileURLToPath } from "node:url";

import { handleRequest } from "./worker.js";

const DEFAULT_HOST = "127.0.0.1";
const DEFAULT_PORT = 8787;
const MAX_BODY_BYTES = 64 * 1024;

export function runtimeEnvironment(environment = process.env) {
  return {
    VPAI_API_KEY:
      environment.VPAI_API_KEY || environment.OPENAI_API_KEY || "",
    VPAI_BASE_URL:
      environment.VPAI_BASE_URL || environment.OPENAI_BASE_URL || "",
    VPAI_MODEL:
      environment.VPAI_MODEL || environment.MODEL_NAME || "",
  };
}

export function createLocalProxyServer({
  environment = process.env,
  workerEnvironment,
} = {}) {
  const upstreamEnvironment =
    workerEnvironment || runtimeEnvironment(environment);

  return http.createServer(async (incomingRequest, outgoingResponse) => {
    try {
      const body = await readBody(incomingRequest);
      const host = incomingRequest.headers.host || DEFAULT_HOST;
      const request = new Request(
        `http://${host}${incomingRequest.url || "/"}`,
        {
          method: incomingRequest.method,
          headers: incomingRequest.headers,
          body: body.length ? body : undefined,
        },
      );
      const response = await handleRequest(request, upstreamEnvironment);

      outgoingResponse.writeHead(
        response.status,
        Object.fromEntries(response.headers.entries()),
      );
      outgoingResponse.end(Buffer.from(await response.arrayBuffer()));
    } catch (error) {
      const status = error?.code === "REQUEST_TOO_LARGE" ? 413 : 500;
      outgoingResponse.writeHead(status, {
        "Content-Type": "application/json; charset=utf-8",
        "Cache-Control": "no-store, max-age=0",
      });
      outgoingResponse.end(
        JSON.stringify({
          error: status === 413 ? "request_too_large" : "local_proxy_error",
        }),
      );
    }
  });
}

async function readBody(request) {
  const chunks = [];
  let totalLength = 0;

  for await (const chunk of request) {
    totalLength += chunk.length;
    if (totalLength > MAX_BODY_BYTES) {
      const error = new Error("Request body is too large");
      error.code = "REQUEST_TOO_LARGE";
      throw error;
    }
    chunks.push(chunk);
  }

  return Buffer.concat(chunks);
}

function runFromCommandLine() {
  const environment = runtimeEnvironment();
  if (!environment.VPAI_API_KEY) {
    process.stderr.write(
      "Missing VPAI_API_KEY or OPENAI_API_KEY. The proxy was not started.\n",
    );
    process.exitCode = 1;
    return;
  }

  const host = process.env.LANGNINJA_PROXY_HOST || DEFAULT_HOST;
  const requestedPort = Number(
    process.env.LANGNINJA_PROXY_PORT || DEFAULT_PORT,
  );
  const port = Number.isInteger(requestedPort) ? requestedPort : DEFAULT_PORT;
  const server = createLocalProxyServer();

  server.listen(port, host, () => {
    process.stdout.write(
      `LangNinja local translation proxy: http://${host}:${port}\n`,
    );
    process.stdout.write("Request bodies and credentials are not logged.\n");
  });
}

const currentFile = fileURLToPath(import.meta.url);
const launchedFile = process.argv[1] ? path.resolve(process.argv[1]) : "";
if (currentFile === launchedFile) {
  runFromCommandLine();
}
