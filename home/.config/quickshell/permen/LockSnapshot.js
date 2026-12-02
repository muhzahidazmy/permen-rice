.pragma library

// Explicit lock-screen allowlist. Never serialize bodies, summaries, actions,
// images, identifiers or raw hints into the lock process, even from legacy rows.
function snapshot(records, enabled, loaded, days, now) {
    const entries = [];
    const cutoff = now - Math.max(1, Math.min(30, days)) * 86400000;
    if (enabled === true && loaded === true && Array.isArray(records)) {
        for (const row of records) {
            if (!row || typeof row !== "object" || row.transient || row.private || row.secret
                || typeof row.appName !== "string" || !Number.isFinite(row.timestamp)
                || row.timestamp < cutoff || row.timestamp > now) continue;
            let hidden = false;
            const hints = row.hints === undefined ? {} : row.hints;
            if (!hints || typeof hints !== "object" || Array.isArray(hints)) continue;
            for (const key in hints) {
                const name = String(key).toLowerCase().replace(/_/g, "-").split("-").pop();
                const value = String(hints[key]).trim().toLowerCase();
                if (["transient", "private", "secret"].includes(name) && !["", "0", "false", "no", "none"].includes(value)) hidden = true;
                if (["privacy", "visibility"].includes(name) && ["private", "secret", "1", "2"].includes(value)) hidden = true;
            }
            if (!hidden) entries.push({appName:row.appName.slice(0,128),timestamp:Math.floor(row.timestamp)});
        }
    }
    entries.sort((a,b) => b.timestamp-a.timestamp);
    return {version:1,ok:true,enabled:enabled===true,loaded:loaded===true,entries:entries.slice(0,30)};
}