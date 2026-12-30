// StockFisch Live Tracker & Anonymous Usage Counter (Cloudflare Worker + D1)
// Stores ONLY: random 32-hex client-generated install ID, timestamps, and app version.
// Never logs or stores IP addresses, Roblox usernames, HWIDs, or personal data.

const GITHUB_REPO = "fuyumura2ono/Stockfisch";
const ID_RE = /^[0-9a-f]{32}$/i;
const VER_RE = /^v?\d+\.\d+\.\d+([-.a-z0-9]{0,16})?$/i;

function json(data, status = 200, cacheSec = 0) {
  const headers = {
    "Content-Type": "application/json; charset=utf-8",
    "Access-Control-Allow-Origin": "*",
    "Cache-Control": cacheSec > 0 ? `public, max-age=${cacheSec}, s-maxage=${cacheSec}` : "no-store",
  };
  return new Response(JSON.stringify(data), { status, headers });
}

function formatCount(n) {
  const num = Number(n) || 0;
  if (num >= 1000000) return `${(num / 1000000).toFixed(1).replace(/\.0$/, "")}M`;
  if (num >= 10000) return `${(num / 1000).toFixed(1).replace(/\.0$/, "")}k`;
  return num.toLocaleString("en-US");
}

function escXml(str) {
  return String(str ?? "")
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;")
    .replace(/'/g, "&apos;");
}

async function queryDbStats(db) {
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

  const verRows = await db
    .prepare(
      `SELECT version, COUNT(*) AS count
       FROM installs
       WHERE version != ''
       GROUP BY version
       ORDER BY count DESC
       LIMIT 8`
    )
    .all();

  const versions = {};
  for (const r of verRows.results || []) {
    versions[r.version] = Number(r.count || 0);
  }

  return {
    total: Number(row?.total || 0),
    active_24h: Number(row?.active_24h || 0),
    online_now: Number(row?.online_now || 0),
    versions,
  };
}

function parseShortCount(val) {
  const s = String(val ?? "").trim().replace(/,/g, "");
  const m = s.match(/^(\d+(?:\.\d+)?)([kKmM])?$/);
  if (!m) return 0;
  let n = parseFloat(m[1]);
  const suffix = (m[2] || "").toLowerCase();
  if (suffix === "k") n *= 1000;
  else if (suffix === "m") n *= 1000000;
  return Math.round(n);
}

async function fetchGitHubStats() {
  const cache = caches.default;
  const cacheReq = new Request("https://gh-cache.internal/stockfisch-github-stats-v3");
  const cached = await cache.match(cacheReq);
  if (cached) {
    try {
      return await cached.json();
    } catch {
      // fall through
    }
  }

  const ghHeaders = {
    "User-Agent": "StockFisch-Stats-Worker",
    Accept: "application/vnd.github+json",
  };

  let downloads = 0;
  let stars = 0;
  let forks = 0;
  let latest_release = "v0.4.0";
  const releases = [];
  let gotRepo = false;
  let gotReleases = false;

  try {
    const [repoRes, relRes] = await Promise.all([
      fetch(`https://api.github.com/repos/${GITHUB_REPO}`, { headers: ghHeaders }),
      fetch(`https://api.github.com/repos/${GITHUB_REPO}/releases?per_page=30`, { headers: ghHeaders }),
    ]);

    if (repoRes.ok) {
      const repo = await repoRes.json();
      stars = Number(repo?.stargazers_count || 0);
      forks = Number(repo?.forks_count || 0);
      gotRepo = true;
    }

    if (relRes.ok) {
      const relList = await relRes.json();
      if (Array.isArray(relList)) {
        for (const rel of relList) {
          let relDl = 0;
          for (const asset of rel.assets || []) {
            relDl += Number(asset.download_count || 0);
          }
          downloads += relDl;
          if (!rel.draft) {
            releases.push({
              tag: String(rel.tag_name || ""),
              downloads: relDl,
              prerelease: Boolean(rel.prerelease),
            });
          }
        }
        const firstStable = relList.find((r) => !r.draft && !r.prerelease) || relList[0];
        if (firstStable?.tag_name) latest_release = String(firstStable.tag_name);
        gotReleases = true;
      }
    }
  } catch {
    // Fall back to Shields.io JSON below.
  }

  if (!gotRepo || !gotReleases) {
    try {
      const [dlRes, stRes, vrRes] = await Promise.all([
        gotReleases ? null : fetch(`https://img.shields.io/github/downloads/${GITHUB_REPO}/total.json`, { headers: ghHeaders }),
        gotRepo ? null : fetch(`https://img.shields.io/github/stars/${GITHUB_REPO}.json`, { headers: ghHeaders }),
        gotReleases ? null : fetch(`https://img.shields.io/github/v/release/${GITHUB_REPO}.json`, { headers: ghHeaders }),
      ]);
      if (dlRes && dlRes.ok) {
        const d = await dlRes.json();
        downloads = parseShortCount(d?.value ?? d?.message);
        gotReleases = downloads > 0;
      }
      if (stRes && stRes.ok) {
        const s = await stRes.json();
        stars = parseShortCount(s?.value ?? s?.message);
        gotRepo = true;
      }
      if (vrRes && vrRes.ok) {
        const v = await vrRes.json();
        const tag = String(v?.value ?? v?.message ?? "").trim();
        if (tag && tag !== "not found") latest_release = tag;
      }
    } catch {
      // Keep fallback values.
    }
  }

  const data = { downloads, stars, forks, latest_release, releases: releases.slice(0, 6) };
  if (gotRepo || gotReleases) {
    await cache.put(
      cacheReq,
      new Response(JSON.stringify(data), {
        headers: { "Content-Type": "application/json", "Cache-Control": "public, max-age=60" },
      })
    );
  }
  return data;
}

function renderCardSvg(stats, gh) {
  const tiles = [
    { label: "ONLINE NOW", value: formatCount(stats.online_now), accent: "#6CD494", dot: true },
    { label: "ACTIVE 24H", value: formatCount(stats.active_24h), accent: "#A78BFA", dot: false },
    { label: "TOTAL USERS", value: formatCount(stats.total), accent: "#4EA8DE", dot: false },
    { label: "DOWNLOADS", value: formatCount(gh.downloads), accent: "#F59E0B", dot: false },
    { label: "STARS", value: formatCount(gh.stars), accent: "#FBBF24", dot: false },
  ];

  const tileW = 146;
  const gap = 12;
  const startX = 20;
  const tileY = 58;
  const tileH = 74;

  const tilesSvg = tiles
    .map((t, idx) => {
      const x = startX + idx * (tileW + gap);
      const dotSvg = t.dot
        ? `<circle cx="${x + 18}" cy="${tileY + 21}" r="4" fill="${t.accent}" class="pulse"/>
           <text x="${x + 28}" y="${tileY + 25}" class="label">${escXml(t.label)}</text>`
        : `<text x="${x + 14}" y="${tileY + 25}" class="label">${escXml(t.label)}</text>`;
      return `
      <g>
        <rect x="${x}" y="${tileY}" width="${tileW}" height="${tileH}" rx="12" fill="#12211a" stroke="#213b2e" stroke-width="1"/>
        <rect x="${x + 14}" y="${tileY + tileH - 3}" width="32" height="3" rx="1.5" fill="${t.accent}" opacity="0.85"/>
        ${dotSvg}
        <text x="${x + 14}" y="${tileY + 57}" class="val" fill="#eef6f1">${escXml(t.value)}</text>
      </g>`;
    })
    .join("");

  return `<?xml version="1.0" encoding="UTF-8"?>
<svg xmlns="http://www.w3.org/2000/svg" width="820" height="152" viewBox="0 0 820 152" role="img" aria-label="StockFisch Live Tracker">
  <defs>
    <linearGradient id="bg" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0%" stop-color="#0d1914"/>
      <stop offset="100%" stop-color="#09110d"/>
    </linearGradient>
    <radialGradient id="glow" cx="15%" cy="0%" r="65%">
      <stop offset="0%" stop-color="#6CD494" stop-opacity="0.16"/>
      <stop offset="100%" stop-color="#6CD494" stop-opacity="0"/>
    </radialGradient>
  </defs>
  <style>
    .title { font: 700 15px -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif; fill: #eef6f1; }
    .sub   { font: 500 11px -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif; fill: #8ba89a; }
    .pill  { font: 600 11px -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif; fill: #6CD494; }
    .label { font: 600 10px -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif; fill: #8ba89a; letter-spacing: 0.7px; }
    .val   { font: 700 24px -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif; }
    @keyframes pulse {
      0%, 100% { opacity: 1; }
      50% { opacity: 0.35; }
    }
    .pulse { animation: pulse 2s ease-in-out infinite; }
  </style>

  <rect x="0.5" y="0.5" width="819" height="151" rx="16" fill="url(#bg)" stroke="#213b2e" stroke-width="1"/>
  <rect x="0.5" y="0.5" width="819" height="151" rx="16" fill="url(#glow)"/>

  <circle cx="28" cy="30" r="5" fill="#6CD494" class="pulse"/>
  <text x="41" y="35" class="title">StockFisch Live Tracker</text>
  <text x="218" y="34" class="sub">Anonymous · Opt-Out · Click for Live Dashboard</text>

  <rect x="726" y="18" width="74" height="24" rx="12" fill="#13291f" stroke="#2c5942" stroke-width="1"/>
  <text x="763" y="34" text-anchor="middle" class="pill">${escXml(gh.latest_release)}</text>

  ${tilesSvg}
</svg>`;
}

function renderDashboardHtml(stats, gh) {
  const verEntries = Object.entries(stats.versions || {});
  const maxVer = Math.max(1, ...verEntries.map(([, c]) => c));
  const verHtml = verEntries.length
    ? verEntries
        .map(([ver, cnt]) => {
          const pct = Math.max(4, Math.round((cnt / maxVer) * 100));
          return `<div class="bar-row">
            <span class="bar-label">${escXml(ver)}</span>
            <div class="bar-track"><div class="bar-fill" style="width:${pct}%"></div></div>
            <span class="bar-val">${escXml(formatCount(cnt))}</span>
          </div>`;
        })
        .join("")
    : `<p class="muted">No version pings recorded yet.</p>`;

  const relHtml = (gh.releases || []).length
    ? gh.releases
        .map(
          (r) => `<div class="rel-row">
            <span class="rel-tag">${escXml(r.tag)}${r.prerelease ? ' <span class="badge-beta">beta</span>' : ""}</span>
            <span class="rel-dl">${escXml(formatCount(r.downloads))} downloads</span>
          </div>`
        )
        .join("")
    : `<div class="rel-row">
         <span class="rel-tag">${escXml(gh.latest_release)} (all releases)</span>
         <span class="rel-dl">${escXml(formatCount(gh.downloads))} downloads</span>
       </div>`;

  return `<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8" />
<meta name="viewport" content="width=device-width,initial-scale=1" />
<title>StockFisch — Live Tracker</title>
<style>
  :root {
    --bg: #08100c; --card: #0e1b15; --tile: #13241c; --border: #213b2e;
    --text: #eef6f1; --sub: #8ba89a; --accent: #6cd494; --cyan: #4ea8de;
    --purple: #a78bfa; --amber: #f59e0b;
  }
  * { box-sizing: border-box; margin: 0; padding: 0; }
  body {
    font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif;
    background: radial-gradient(circle at 20% 0%, rgba(108,212,148,0.14), transparent 55%), var(--bg);
    color: var(--text); min-height: 100vh; padding: 36px 20px;
  }
  .wrap { max-width: 860px; margin: 0 auto; }
  .head { display: flex; align-items: center; justify-content: space-between; flex-wrap: wrap; gap: 12px; margin-bottom: 24px; }
  .brand { display: flex; align-items: center; gap: 12px; }
  .dot { width: 10px; height: 10px; border-radius: 50%; background: var(--accent); box-shadow: 0 0 12px var(--accent); animation: pulse 2s infinite; }
  @keyframes pulse { 0%,100% { opacity: 1; } 50% { opacity: 0.35; } }
  h1 { font-size: 22px; font-weight: 700; letter-spacing: -0.3px; }
  .sub { font-size: 13px; color: var(--sub); margin-top: 2px; }
  .actions { display: flex; gap: 10px; align-items: center; }
  .btn {
    text-decoration: none; font-size: 13px; font-weight: 600; padding: 8px 14px;
    border-radius: 10px; border: 1px solid var(--border); color: var(--text); background: var(--card);
    transition: border-color .15s, background .15s;
  }
  .btn:hover { border-color: var(--accent); background: #14281f; }
  .btn.primary { background: var(--accent); color: #07150e; border-color: var(--accent); }
  .btn.primary:hover { filter: brightness(1.06); }
  .grid { display: grid; grid-template-columns: repeat(auto-fit, minmax(150px, 1fr)); gap: 12px; margin-bottom: 20px; }
  .tile {
    background: var(--card); border: 1px solid var(--border); border-radius: 14px; padding: 16px 18px;
    position: relative; overflow: hidden;
  }
  .tile::after { content: ""; position: absolute; left: 18px; bottom: 0; width: 34px; height: 3px; border-radius: 3px 3px 0 0; background: var(--c, var(--accent)); }
  .tile .lbl { font-size: 11px; font-weight: 600; letter-spacing: 0.7px; color: var(--sub); text-transform: uppercase; }
  .tile .num { font-size: 30px; font-weight: 700; margin-top: 8px; }
  .panels { display: grid; grid-template-columns: repeat(auto-fit, minmax(300px, 1fr)); gap: 16px; }
  .panel { background: var(--card); border: 1px solid var(--border); border-radius: 14px; padding: 18px 20px; }
  .panel h2 { font-size: 14px; font-weight: 600; color: var(--text); margin-bottom: 14px; display: flex; justify-content: space-between; }
  .bar-row { display: grid; grid-template-columns: 74px 1fr 48px; gap: 10px; align-items: center; margin-bottom: 10px; font-size: 13px; }
  .bar-label { color: var(--text); font-weight: 600; }
  .bar-track { height: 8px; background: var(--tile); border-radius: 99px; overflow: hidden; }
  .bar-fill { height: 100%; background: linear-gradient(90deg, var(--accent), var(--cyan)); border-radius: 99px; }
  .bar-val { text-align: right; color: var(--sub); font-variant-numeric: tabular-nums; }
  .rel-row { display: flex; justify-content: space-between; align-items: center; padding: 8px 0; border-bottom: 1px solid rgba(33,59,46,0.55); font-size: 13px; }
  .rel-row:last-child { border-bottom: none; }
  .rel-tag { font-weight: 600; }
  .rel-dl { color: var(--sub); font-variant-numeric: tabular-nums; }
  .badge-beta { font-size: 10px; padding: 2px 6px; border-radius: 6px; background: rgba(167,139,250,0.16); color: var(--purple); margin-left: 6px; }
  .muted { color: var(--sub); font-size: 13px; }
  .foot { margin-top: 22px; font-size: 12px; color: var(--sub); display: flex; justify-content: space-between; flex-wrap: wrap; gap: 8px; }
  .foot a { color: var(--accent); text-decoration: none; }
</style>
</head>
<body>
  <div class="wrap">
    <div class="head">
      <div class="brand">
        <div class="dot"></div>
        <div>
          <h1>StockFisch Live Tracker</h1>
          <div class="sub">Anonymous usage stats &amp; GitHub release metrics · Auto-refreshes every 30s</div>
        </div>
      </div>
      <div class="actions">
        <a class="btn" href="/stats">JSON API</a>
        <a class="btn primary" href="https://github.com/${GITHUB_REPO}" target="_blank" rel="noopener">GitHub Repo</a>
      </div>
    </div>

    <div class="grid">
      <div class="tile" style="--c:var(--accent)"><div class="lbl">Online Now</div><div class="num" id="v-online">${escXml(formatCount(stats.online_now))}</div></div>
      <div class="tile" style="--c:var(--purple)"><div class="lbl">Active Today</div><div class="num" id="v-daily">${escXml(formatCount(stats.active_24h))}</div></div>
      <div class="tile" style="--c:var(--cyan)"><div class="lbl">Total Users</div><div class="num" id="v-total">${escXml(formatCount(stats.total))}</div></div>
      <div class="tile" style="--c:var(--amber)"><div class="lbl">Downloads</div><div class="num" id="v-dl">${escXml(formatCount(gh.downloads))}</div></div>
      <div class="tile" style="--c:#fbbf24"><div class="lbl">GitHub Stars</div><div class="num" id="v-stars">${escXml(formatCount(gh.stars))}</div></div>
    </div>

    <div class="panels">
      <div class="panel">
        <h2><span>Versions</span><span class="sub">Latest: ${escXml(gh.latest_release)}</span></h2>
        ${verHtml}
      </div>
      <div class="panel">
        <h2><span>Release Downloads</span><span class="sub">GitHub Releases</span></h2>
        ${relHtml}
      </div>
    </div>

    <div class="foot">
      <span>Privacy: random client-generated ID + version only. Zero IPs, zero Roblox names, opt-out in Settings.</span>
      <a href="https://github.com/${GITHUB_REPO}/blob/main/telemetry-worker/src/index.js" target="_blank" rel="noopener">Inspect server source</a>
    </div>
  </div>
  <script>
    setInterval(async () => {
      try {
        const r = await fetch('/stats', { cache: 'no-store' });
        if (!r.ok) return;
        const d = await r.json();
        document.getElementById('v-online').textContent = (d.online_now ?? 0).toLocaleString();
        document.getElementById('v-daily').textContent = (d.active_24h ?? 0).toLocaleString();
        document.getElementById('v-total').textContent = (d.total ?? 0).toLocaleString();
        if (d.github) {
          document.getElementById('v-dl').textContent = (d.github.downloads ?? 0).toLocaleString();
          document.getElementById('v-stars').textContent = (d.github.stars ?? 0).toLocaleString();
        }
      } catch {}
    }, 30000);
  </script>
</body>
</html>`;
}

function safeEqual(a, b) {
  if (typeof a !== "string" || typeof b !== "string" || a.length === 0 || a.length !== b.length)
    return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

async function updatePeaks(db, now) {
  const row = await db
    .prepare(
      `SELECT
         COALESCE(SUM(CASE WHEN last_seen >= ?1 THEN 1 ELSE 0 END), 0) AS active_24h,
         COALESCE(SUM(CASE WHEN last_seen >= ?2 THEN 1 ELSE 0 END), 0) AS online_now
       FROM installs`
    )
    .bind(now - 86400, now - 600)
    .first();

  const online = Number(row?.online_now || 0);
  const daily = Number(row?.active_24h || 0);

  await db.batch([
    db
      .prepare(
        `INSERT INTO meta (key, value, updated_at) VALUES ('peak_online', ?1, ?2)
         ON CONFLICT(key) DO UPDATE SET
           value = CASE WHEN excluded.value > meta.value THEN excluded.value ELSE meta.value END,
           updated_at = CASE WHEN excluded.value > meta.value THEN excluded.updated_at ELSE meta.updated_at END`
      )
      .bind(online, now),
    db
      .prepare(
        `INSERT INTO meta (key, value, updated_at) VALUES ('peak_24h', ?1, ?2)
         ON CONFLICT(key) DO UPDATE SET
           value = CASE WHEN excluded.value > meta.value THEN excluded.value ELSE meta.value END,
           updated_at = CASE WHEN excluded.value > meta.value THEN excluded.updated_at ELSE meta.updated_at END`
      )
      .bind(daily, now),
  ]);
}

async function queryPrivateStats(db) {
  const now = Math.floor(Date.now() / 1000);
  const [base, newRow, metaRows] = await Promise.all([
    queryDbStats(db),
    db.prepare(`SELECT COUNT(*) AS new_24h FROM installs WHERE first_seen >= ?1`).bind(now - 86400).first(),
    db.prepare(`SELECT key, value, updated_at FROM meta WHERE key IN ('peak_online', 'peak_24h')`).all(),
  ]);

  const peaks = {
    peak_online: base.online_now,
    peak_online_at: null,
    peak_24h: base.active_24h,
    peak_24h_at: null,
  };
  for (const r of metaRows.results || []) {
    if (r.key === "peak_online" && Number(r.value) >= peaks.peak_online) {
      peaks.peak_online = Number(r.value);
      peaks.peak_online_at = new Date(Number(r.updated_at) * 1000).toISOString();
    }
    if (r.key === "peak_24h" && Number(r.value) >= peaks.peak_24h) {
      peaks.peak_24h = Number(r.value);
      peaks.peak_24h_at = new Date(Number(r.updated_at) * 1000).toISOString();
    }
  }
  return { ...base, new_24h: Number(newRow?.new_24h || 0), ...peaks };
}

function renderAdminHtml(priv, gh) {
  const fmtTime = (iso) => (iso ? iso.replace("T", " ").replace(".000Z", " UTC") : "just now");
  return `<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8"/><meta name="viewport" content="width=device-width,initial-scale=1"/>
<title>StockFisch — Private Peak Tracker</title>
<style>
  body { font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif; background: #08100c; color: #eef6f1; padding: 32px 20px; }
  .wrap { max-width: 780px; margin: 0 auto; }
  h1 { font-size: 20px; margin-bottom: 6px; }
  .sub { color: #8ba89a; font-size: 13px; margin-bottom: 20px; }
  .grid { display: grid; grid-template-columns: repeat(auto-fit, minmax(170px, 1fr)); gap: 12px; }
  .tile { background: #0e1b15; border: 1px solid #213b2e; border-radius: 14px; padding: 16px; }
  .lbl { font-size: 11px; color: #8ba89a; letter-spacing: 0.7px; text-transform: uppercase; font-weight: 600; }
  .num { font-size: 30px; font-weight: 700; margin-top: 6px; color: #6cd494; }
  .meta { font-size: 11px; color: #8ba89a; margin-top: 6px; }
</style></head><body><div class="wrap">
  <h1>StockFisch Private Peak Tracker</h1>
  <div class="sub">Owner-only metrics · Not exposed on public endpoints or GitHub</div>
  <div class="grid">
    <div class="tile"><div class="lbl">All-Time Peak Online</div><div class="num">${escXml(formatCount(priv.peak_online))}</div><div class="meta">${escXml(fmtTime(priv.peak_online_at))}</div></div>
    <div class="tile"><div class="lbl">All-Time Peak 24h</div><div class="num">${escXml(formatCount(priv.peak_24h))}</div><div class="meta">${escXml(fmtTime(priv.peak_24h_at))}</div></div>
    <div class="tile"><div class="lbl">Online Now</div><div class="num">${escXml(formatCount(priv.online_now))}</div><div class="meta">Last 10 min</div></div>
    <div class="tile"><div class="lbl">New Users (24h)</div><div class="num">${escXml(formatCount(priv.new_24h))}</div><div class="meta">First-time installs</div></div>
    <div class="tile"><div class="lbl">Total Unique Users</div><div class="num">${escXml(formatCount(priv.total))}</div><div class="meta">All-time</div></div>
    <div class="tile"><div class="lbl">GitHub Downloads</div><div class="num">${escXml(formatCount(gh.downloads))}</div><div class="meta">Latest: ${escXml(gh.latest_release)}</div></div>
  </div>
</div></body></html>`;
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

      // Soft edge cooldown (45s per install ID) so accidental loops cannot spam D1 writes.
      const cache = caches.default;
      const rlReq = new Request(`https://rl.internal/ping/${id}`);
      if (await cache.match(rlReq)) {
        return json({ ok: true, cached: true });
      }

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

      try {
        await updatePeaks(env.DB, now);
      } catch {
        // Never fail a user ping if meta table is unavailable.
      }

      await cache.put(
        rlReq,
        new Response("1", { headers: { "Cache-Control": "public, max-age=45" } })
      );

      return json({ ok: true });
    }

    if (request.method === "GET" && path === "/admin") {
      const secret = env.ADMIN_KEY || "";
      const qKey = url.searchParams.get("key") || "";
      const auth = request.headers.get("Authorization") || "";
      const bKey = auth.startsWith("Bearer ") ? auth.slice(7).trim() : "";
      if (!secret || (!safeEqual(qKey, secret) && !safeEqual(bKey, secret))) {
        return json({ error: "not found" }, 404);
      }
      const [priv, gh] = await Promise.all([queryPrivateStats(env.DB), fetchGitHubStats()]);
      const wantsJson = url.searchParams.get("format") === "json" || !(request.headers.get("Accept") || "").includes("text/html");
      if (wantsJson) {
        return json({ ...priv, github: gh }, 200, 0);
      }
      return new Response(renderAdminHtml(priv, gh), {
        status: 200,
        headers: {
          "Content-Type": "text/html; charset=utf-8",
          "Cache-Control": "no-store",
          "X-Robots-Tag": "noindex, nofollow",
        },
      });
    }

    if (request.method === "GET" && path === "/") {
      const [stats, gh] = await Promise.all([queryDbStats(env.DB), fetchGitHubStats()]);
      return new Response(renderDashboardHtml(stats, gh), {
        status: 200,
        headers: {
          "Content-Type": "text/html; charset=utf-8",
          "Cache-Control": "public, max-age=30, s-maxage=30",
        },
      });
    }

    if (request.method === "GET" && path === "/card.svg") {
      const [stats, gh] = await Promise.all([queryDbStats(env.DB), fetchGitHubStats()]);
      return new Response(renderCardSvg(stats, gh), {
        status: 200,
        headers: {
          "Content-Type": "image/svg+xml; charset=utf-8",
          "Cache-Control": "public, max-age=60, s-maxage=60",
        },
      });
    }

    if (request.method === "GET" && path === "/stats") {
      const [stats, gh] = await Promise.all([queryDbStats(env.DB), fetchGitHubStats()]);
      return json({ ...stats, github: gh }, 200, 60);
    }

    if (request.method === "GET" && path === "/badge/total") {
      const { total } = await queryDbStats(env.DB);
      return json({ schemaVersion: 1, label: "total users", message: formatCount(total), color: "6CD494" }, 200, 60);
    }

    if (request.method === "GET" && path === "/badge/online") {
      const { online_now } = await queryDbStats(env.DB);
      return json({ schemaVersion: 1, label: "online now", message: formatCount(online_now), color: "4EA8DE" }, 200, 60);
    }

    if (request.method === "GET" && path === "/badge/daily") {
      const { active_24h } = await queryDbStats(env.DB);
      return json({ schemaVersion: 1, label: "active today", message: formatCount(active_24h), color: "A78BFA" }, 200, 60);
    }

    if (request.method === "GET" && path === "/badge/downloads") {
      const gh = await fetchGitHubStats();
      return json({ schemaVersion: 1, label: "downloads", message: formatCount(gh.downloads), color: "F59E0B" }, 200, 120);
    }

    return json({ error: "not found" }, 404);
  },
};
