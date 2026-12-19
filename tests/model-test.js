// node tests/model-test.js
const fs = require("fs"), path = require("path"), assert = require("assert")
const source = fs.readFileSync(path.join(__dirname, "../Model.js"), "utf8").replace(".pragma library", "")
const names = [...source.matchAll(/^(?:function|var) (\w+)/gm)].map(m => m[1])
const M = new Function(source + "\nreturn {" + names.join(",") + "}")()

const home = "/home/me", now = 1000000
const raw = (key, ts, more) => Object.assign({ key, ts, closed_ts: ts + 5, closed_reason: "expired", app: "Slack",
  source: "Slack", summary: "Hi " + key, body: "text", execArgv: "", execActions: "" }, more)
const history = list => M.parseHistory(JSON.stringify(list), home)
const roundTrip = state => M.parseState(M.serialise(state), home)

let s = M.emptyState(now - 100)
s = M.ingest(s, history([raw("b", now - 10), raw("a", now - 20)]), now)
assert.deepEqual(s.entries.map(e => e.key), ["b", "a"])
assert.equal(M.newCount(s), 2)

// Kept long after the daemon forgot it.
const later = now + 400 * 86400
assert.equal(M.ingest(roundTrip(s), [], later).entries.length, 2)

// Cleared ones stay gone, though the daemon still lists them.
let c = M.clear(s, [s.entries[0].id], now)
c = M.ingest(roundTrip(c), history([raw("b", now - 10), raw("a", now - 20)]), now + 60)
assert.deepEqual(c.entries.map(e => e.key), ["a"])
assert.equal(M.ingest(M.clearAll(s, now), history([raw("b", now - 10), raw("a", now - 20)]), now).entries.length, 0)
assert.deepEqual(Object.keys(M.clearAll({ entries: [], cleared: { old: now }, seen: 0 }, now + 3 * 86400).cleared), [])

// Nothing new is the same object: no write.
assert.strictEqual(M.ingest(s, history([raw("a", now - 20)]), now), s)

// An update replaces the version before it; an older one does not.
let u = M.ingest(s, history([raw("a", now - 1, { summary: "Later" })]), now)
assert.deepEqual(u.entries.map(e => e.summary), ["Later", "Hi b"])
assert.strictEqual(M.ingest(u, history([raw("a", now - 20)]), now), u)

// New means unseen: not dismissed, and since the last look.
assert.equal(M.newCount(M.markSeen(s, now)), 0)
assert.equal(M.newCount(M.ingest(M.emptyState(0), history([raw("d", now, { closed_reason: "dismissed" }), raw("q", now, { closed_reason: "silenced" })]), now)), 1)

// The bound drops the oldest, and they don't come back.
const many = Array.from({ length: 450 }, (_, i) => raw("m" + i, now - i))
let big = M.ingest(M.emptyState(0), history(many), now)
big = M.ingest(big, history(Array.from({ length: 100 }, (_, i) => raw("n" + i, now + 1 + i))), now)
assert.equal(big.entries.length, M.MAX_ENTRIES)
assert.strictEqual(M.ingest(big, history(many), now), big)

// Markup never survives as markup, and text that only looks like it does.
assert.equal(M.plain('<b>a</b> <img src="http://x/y"> &amp; &lt;3', 99), "a & <3")
assert.equal(M.plain("List<String> x", 99), "List<String> x")

// Commands: lists only, kept over a save; pictures only from home.
const shot = M.ingest(M.emptyState(0), history([raw("p", now, { execArgv: '["xdg-open","/home/me/a b.png"]',
  execActions: '[{"label":"Edit","argv":["edit","x"]},{"label":"Bad","argv":["-x"]}]' })]), now)
const p = roundTrip(shot).entries[0]
assert.deepEqual(p.execArgv, ["xdg-open", "/home/me/a b.png"])
assert.equal(p.picture, "/home/me/a b.png")
assert.deepEqual(p.execActions, [{ label: "Edit", argv: ["edit", "x"] }])
assert.equal(M.pictureOf(["x", "/home/me/../you/a.png"], home), "")
assert.equal(M.argvOf("rm -rf"), null)

// Damaged files read as nothing.
assert.equal(M.parseState("{oops", home), null)
assert.deepEqual(M.parseHistory('{"a":1}', home), [])
assert.deepEqual(M.parseHistory('[null,1,{"key":"../x","ts":1}]', home), [])

// Stacks, newest app first, opening a page at a time.
const g = M.groups(M.ingest(M.emptyState(0), history([raw("1", 10), raw("2", 20, { app: "Mail" }), raw("3", 30),
  raw("4", 5, { app: "Chromium", source: "mail.example.com" }), raw("5", 4, { app: "notify-send" })]), now))
assert.deepEqual(g.map(x => x.id), ["app:slack", "app:mail", "web:mail.example.com", "system"])
assert.deepEqual(M.rows(g, {}).slice(0, 4), ["h:app:slack", "c:3@30", "m:app:slack", "h:app:mail"])
assert.deepEqual(M.rows(g, { "app:slack": 21 }).slice(0, 4), ["h:app:slack", "c:3@30", "c:1@10", "m:app:slack"])
assert.deepEqual([M.nextShown(30, 1), M.nextShown(30, 21), M.nextShown(30, 41)], [21, 41, 1])

console.log("ok")
