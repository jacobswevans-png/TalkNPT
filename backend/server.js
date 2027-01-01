import http from "node:http";

const PORT = Number(process.env.PORT || 8080);
const API_KEY = process.env.OPENAI_API_KEY;
const API_URL = process.env.OPENAI_BASE_URL || "https://api.openai.com/v1/chat/completions";
const MODEL = process.env.OPENAI_MODEL || "gpt-4o-mini";
const SYSTEM = "You are TalkNPT, a friendly, helpful AI assistant made by BackAI. Be clear, honest, and useful.";

const windows = new Map();
const WINDOW_MS = 60_000;
const MAX_REQUESTS = 12;
const MAX_BODY = 64 * 1024;

function send(res, status, payload) {
  res.writeHead(status, {
    "Content-Type": "application/json; charset=utf-8",
    "Cache-Control": "no-store"
  });
  res.end(JSON.stringify(payload));
}

function allowed(ip) {
  const now = Date.now();
  const current = windows.get(ip);
  if (!current || now - current.started > WINDOW_MS) {
    windows.set(ip, { started: now, count: 1 });
    return true;
  }
  current.count += 1;
  return current.count <= MAX_REQUESTS;
}

const server = http.createServer(async (req, res) => {
  if (req.method === "GET" && req.url === "/health") {
    return send(res, 200, { ok: true, service: "TalkNPT backend" });
  }
  if (req.method !== "POST" || req.url !== "/api/chat") {
    return send(res, 404, { error: "Not found" });
  }
  if (!API_KEY) {
    return send(res, 503, { error: "AI provider is not configured" });
  }

  const ip = (req.headers["x-forwarded-for"] || req.socket.remoteAddress || "unknown").toString().split(",")[0].trim();
  if (!allowed(ip)) {
    return send(res, 429, { error: "Too many requests. Please wait a minute." });
  }

  try {
    let raw = "";
    for await (const chunk of req) {
      raw += chunk;
      if (raw.length > MAX_BODY) {
        req.destroy();
        return;
      }
    }

    const body = JSON.parse(raw || "{}");
    if (!Array.isArray(body.messages) || body.messages.length === 0) {
      return send(res, 400, { error: "messages must be a non-empty array" });
    }

    const messages = body.messages.slice(-20).map((item) => {
      if (!item || !["user", "assistant"].includes(item.role) || typeof item.content !== "string") {
        throw new Error("Invalid message format");
      }
      return { role: item.role, content: item.content.slice(0, 12000) };
    });

    const upstream = await fetch(API_URL, {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        Authorization: `Bearer ${API_KEY}`
      },
      body: JSON.stringify({
        model: MODEL,
        messages: [{ role: "system", content: SYSTEM }, ...messages]
      }),
      signal: AbortSignal.timeout(55_000)
    });

    const data = await upstream.json().catch(() => ({}));
    if (!upstream.ok) {
      console.error("AI provider error:", upstream.status, data.error?.message || "unknown");
      return send(res, 502, { error: "The AI provider request failed" });
    }

    const reply = data.choices?.[0]?.message?.content?.trim();
    if (!reply) return send(res, 502, { error: "The AI provider returned no reply" });
    return send(res, 200, { reply });
  } catch (error) {
    console.error("Chat request failed:", error.message);
    return send(res, 400, { error: "Unable to process the chat request" });
  }
});

server.listen(PORT, "0.0.0.0", () => {
  console.log(`TalkNPT backend listening on port ${PORT}`);
});
