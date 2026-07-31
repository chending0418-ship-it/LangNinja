import assert from "node:assert/strict";
import test from "node:test";

import {
  createLocalProxyServer,
  runtimeEnvironment,
} from "./local-server.js";

test("maps Jingsen LearningCenter environment names without copying secrets", () => {
  assert.deepEqual(
    runtimeEnvironment({
      OPENAI_API_KEY: "test-key",
      OPENAI_BASE_URL: "https://provider.example/v1",
      MODEL_NAME: "test-model",
    }),
    {
      VPAI_API_KEY: "test-key",
      VPAI_BASE_URL: "https://provider.example/v1",
      VPAI_MODEL: "test-model",
    },
  );
});

test("serves worker health checks over localhost", async (context) => {
  const server = createLocalProxyServer({
    workerEnvironment: { VPAI_API_KEY: "test-only" },
  });
  await new Promise((resolve) => server.listen(0, "127.0.0.1", resolve));
  context.after(() => server.close());

  const address = server.address();
  const response = await fetch(
    `http://127.0.0.1:${address.port}/health`,
  );

  assert.equal(response.status, 200);
  assert.deepEqual(await response.json(), { status: "ok" });
  assert.match(response.headers.get("cache-control"), /no-store/);
});
