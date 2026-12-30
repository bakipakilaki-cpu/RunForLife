/* Which versions of a game exist. GitHub knows first, but answers only 60 questions an hour for one internet
   connection (a whole home or school). Then the list from our own website is used too: it has no such limit. */
const { cmpVer, getJSON } = require('./util');

// The files of one game in a list of releases, newest version first.
function versionsOf(g, rels) {
  const re = new RegExp('^' + (g.tagPrefix || 'v').replace(/[.*+?^${}()|[\]\\]/g, '\\$&') + '(\\d+\\.\\d+\\.\\d+)$');
  return rels.filter((r) => !r.draft && !r.prerelease && re.test(r.tag)).map((r) => {
    const files = {};
    // Files of a paid game are locked. They are listed apart from "assets", so apps older than 1.3 do not offer them.
    for (const [os, name] of Object.entries(g.paidAssets || g.assets)) {
      const a = r.assets.find((x) => x.name === name);
      if (a) files[os] = { url: a.url, size: a.size, ...(g.paidAssets ? { locked: true } : {}), ...(a.digest.startsWith('sha256:') ? { sha256: a.digest.slice(7) } : {}) };
    }
    return { version: re.exec(r.tag)[1], date: r.date, files };
  }).filter((v) => Object.keys(v.files).length).sort((a, b) => cmpVer(b.version, a.version));
}

// Every version of both lists once; where both have it, the first list counts.
function merge(first, second) {
  const all = [...first, ...second.filter((v) => !first.some((x) => x.version === v.version))];
  return all.sort((a, b) => cmpVer(b.version, a.version));
}

const fromSite = (g) => g.paidVersions || g.versions || [];

/** The versions to show. rels: GitHub's list (maybe an old copy), fresh: GitHub answered just now. */
function versionsFor(g, rels, fresh) {
  const list = rels ? versionsOf(g, rels) : [];
  return fresh && list.length ? list : merge(list, fromSite(g));
}

/* One question for each repository, also when several games live in it. cache: { [repo]: { etag, data } } */
function reader(cache, save) {
  const asking = {};
  return (repo) => asking[repo] || (asking[repo] = (async () => {
    try {
      const res = await getJSON(`https://api.github.com/repos/${repo}/releases?per_page=100`, { etag: (cache[repo] || {}).etag });
      if (!res.notModified) {
        cache[repo] = { etag: res.etag, data: res.data.map((r) => ({ tag: r.tag_name, draft: r.draft, prerelease: r.prerelease, date: (r.published_at || '').slice(0, 10), assets: (r.assets || []).map((a) => ({ name: a.name, size: a.size, url: a.browser_download_url, digest: a.digest || '' })) })) };
        save();
      }
      return true;
    } catch { return false; /* offline, or too many questions */ } finally { delete asking[repo]; }
  })());
}

module.exports = { versionsOf, versionsFor, merge, reader };
