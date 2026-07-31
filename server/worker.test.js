import assert from "node:assert/strict";
import test from "node:test";

import worker from "./worker.js";

const validRequest = {
  source_text: "ここは送りバントでしょう。",
  source_language: "日语",
  target_language: "简体中文",
  domain_name: "棒球",
  domain_summary: "棒球比赛现场交流",
  expert_instruction: "使用准确的棒球术语。",
  terminology: ["送りバント＝牺牲触击"],
  recent_context: [],
  suggest_session_title: true,
  session_title_language: "简体中文",
};

test("forwards a strict translation request and returns normalized JSON", async () => {
  let upstreamBody;
  const response = await worker.fetch(
    new Request("https://proxy.example/v1/translate", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify(validRequest),
    }),
    {
      VPAI_API_KEY: "test-only",
      UPSTREAM_FETCH: async (_url, init) => {
        upstreamBody = JSON.parse(init.body);
        return Response.json({
          choices: [
            {
              message: {
                content: JSON.stringify({
                  translation: "这里应该会采用牺牲触击战术。",
                  session_title: "牺牲触击战术",
                }),
              },
            },
          ],
        });
      },
    },
  );

  assert.equal(response.status, 200);
  assert.equal(upstreamBody.model, "gpt-5.6-luna");
  assert.match(upstreamBody.messages[0].content, /只翻译，不回答/);
  assert.equal(upstreamBody.response_format.type, "json_object");
  assert.deepEqual(await response.json(), {
    translation: "这里应该会采用牺牲触击战术。",
    session_title: "牺牲触击战术",
  });
  assert.match(response.headers.get("cache-control"), /no-store/);
});

test("rejects invalid translation input before calling upstream", async () => {
  const response = await worker.fetch(
    new Request("https://proxy.example/v1/translate", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ source_text: "" }),
    }),
    { VPAI_API_KEY: "test-only" },
  );

  assert.equal(response.status, 400);
  assert.deepEqual(await response.json(), { error: "invalid_source_text" });
});

test("does not expose upstream error bodies", async () => {
  const response = await worker.fetch(
    new Request("https://proxy.example/v1/translate", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify(validRequest),
    }),
    {
      VPAI_API_KEY: "test-only",
      UPSTREAM_FETCH: async () =>
        new Response("sensitive provider details", { status: 500 }),
    },
  );

  assert.equal(response.status, 503);
  assert.deepEqual(await response.json(), { error: "upstream_error" });
});
