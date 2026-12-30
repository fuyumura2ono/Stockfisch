// StockFisch Anonymous Usage Counter (Cloudflare Worker + D1)
// Stores ONLY: random 32-hex client-generated install ID, timestamps, and app version.
// Never logs or stores IP addresses, Roblox usernames, HWIDs, or personal data.

const ID_RE = /^[0-9a-f]{32}$/i;
const VER_RE = /^v?\d+\.\d+\.\d+([-.a-z0-9]{0,16})?$/i;

function json(data, status = 200, cacheSec = 0) {
  const headers = {
    "Content-Type": "application/json; charset=utf-8",
    "Access-Control-Allow-Origin": "*",
  };
  if (cacheSec > 0) {
    headers["Cache-Control"] = `public, max-age=${cacheSec}`;
  } else {
    headers["Cache-Control"] = "no-store";
  }
  return new Response(JSON.stringify(data), { status, headers });
}

function formatCount(n) {
  const num = Number(n) || 0;
  if (num >= 1000000) return `${(num / 1000000).toFixed(1).replace(/\.0$/, "")}M`;
  if (num >= 10000) return `${(num / 1000).toFixed(1).replace(/\.0$/, "")}k`;
  return num.toLocaleString("en-US");
}

async function queryStats(db) {
  const now = Math.floor(Date.now() / 1000);
  const row = await db
    .prepare(
      `SELECT
         COUNT(*) AS total,
         COALESCE(SUM(CASE WHEN last_seen >= ?1 THEN 1 ELSE 0 END), 0) AS active_24h,
         COALESCE(SUM(CASE WHEN last_seen >= ?2 THEN 1 ELSE 0 END), 0) AS online_now
       FROM installs`
    )
    .bind(now - 86400, now - 600)
    .first();

  return {
    total: Number(row?.total || 0),
    active_24h: Number(row?.active_24h || 0),
    online_now: Number(row?.online_now || 0),
  };
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    const path = url.pathname.replace(/\/+$/, "") || "/";

    if (request.method === "OPTIONS") {
      return new Response(null, {
        status: 204,
        headers: {
          "Access-Control-Allow-Origin": "*",
          "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
          "Access-Control-Allow-Headers": "Content-Type",
        },
      });
    }

    if (request.method === "POST" && path === "/ping") {
      let body;
      try {
        body = await request.json();
      } catch {
        return json({ error: "invalid json" }, 400);
      }

      const rawId = typeof body?.id === "string" ? body.id.trim() : "";
      if (!ID_RE.test(rawId)) {
        return json({ error: "invalid id" }, 400);
      }
      const id = rawId.toLowerCase();

      let ver = typeof body?.v === "string" ? body.v.trim() : "";
      if (ver && !VER_RE.test(ver)) ver = "";

      const now = Math.floor(Date.now() / 1000);
      await env.DB.prepare(
        `INSERT INTO installs (id, first_seen, last_seen, version)
         VALUES (?1, ?2, ?2, ?3)
         ON CONFLICT(id) DO UPDATE SET
           last_seen = excluded.last_seen,
           version = CASE WHEN excluded.version != '' THEN excluded.version ELSE installs.version END`
      )
        .bind(id, now, ver)
        .run();

      return json({ ok: true });
    }

    if (request.method === "GET" && (path === "/" || path === "/stats")) {
      const stats = await queryStats(env.DB);
      const verRows = await env.DB.prepare(
        `SELECT version, COUNT(*) AS count
         FROM installs
         WHERE version != ''
         GROUP BY version
         ORDER BY count DESC
         LIMIT 10`
      ).all();
      const versions = {};
      for (const r of verRows.results || []) {
        versions[r.version] = Number(r.count || 0);
      }
      return json({ ...stats, versions }, 200, 60);
    }

    if (request.method === "GET" && path === "/badge/total") {
      const { total } = await queryStats(env.DB);
      return json(
        {
          schemaVersion: 1,
          label: "total users",
          message: formatCount(total),
          color: "6CD494",
        },
        200,
        60
      );
    }

    if (request.method === "GET" && path === "/badge/online") {
      const { online_now } = await queryStats(env.DB);
      return json(
        {
          schemaVersion: 1,
          label: "online now",
          message: formatCount(online_now),
          color: "4EA8DE",
        },
        200,
        60
      );
    }

    if (request.method === "GET" && path === "/badge/daily") {
      const { active_24h } = await queryStats(env.DB);
      return json(
        {
          schemaVersion: 1,
          label: "active today",
          message: formatCount(active_24h),
          color: "A78BFA",
        },
        200,
        60
      );
    }

    return json({ error: "not found" }, 404);
  },
};
