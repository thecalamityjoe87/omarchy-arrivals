// Pure functions behind the notification center, with no QML in them so they
// can be tested in node (tests/model-test.js).
//
// Omarchy's notification daemon writes each notification that leaves the
// screen to history.json and forgets it a day later. ingest() copies new ones
// into the center's own state, where they stay until cleared.
.pragma library

// A bound on the file, not a retention rule: past it the oldest go.
var MAX_ENTRIES = 500
var MAX_FILE = 8 * 1024 * 1024
// The daemon still holds a cleared notification for up to 24 hours, so its id
// is remembered longer than that or the next read would bring it back.
var CLEARED_HOURS = 48
// How many more an app's stack shows each time it is asked for more.
var PAGE = 20

var KEY = /^[A-Za-z0-9_-]{1,120}$/
var ICON = /^[A-Za-z0-9_.-]{1,256}$/
var HOST = /^[a-z0-9-]+(\.[a-z0-9-]+)+$/
var PICTURE = /\.(png|jpe?g|webp|gif|bmp)$/i

function number(value) { return typeof value === "number" && isFinite(value) ? value : 0 }

// Notification bodies may hold a little markup. It is drawn as plain text, so
// the tags the spec allows go, and entities are decoded after, never before.
function plain(value, max) {
  if (typeof value !== "string") return ""
  var text = value.slice(0, max * 4)
    .replace(/<br\s*\/?>/gi, "\n")
    .replace(/<\/?(?:a|b|i|u|s|em|strong|img)(?:\s[^>]*)?\/?>/gi, "")
    .replace(/&#(\d{1,7});/g, function(whole, n) { return character(parseInt(n, 10)) })
    .replace(/&#x([0-9a-f]{1,6});/gi, function(whole, n) { return character(parseInt(n, 16)) })
    .replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, "\"")
    .replace(/&apos;/g, "'").replace(/&nbsp;/g, " ").replace(/&amp;/g, "&")
    // Control characters, and the ones that reorder the text around them.
    .replace(/[\u0000-\u0008\u000b-\u001f\u007f-\u009f\u202a-\u202e\u2066-\u2069]/g, "")
    .replace(/[ \t]+/g, " ").replace(/\n\s*\n+/g, "\n").trim()
  return text.length > max ? text.slice(0, max - 1) + "…" : text
}

function character(code) {
  return code > 0 && code <= 0x10ffff && !(code >= 0xd800 && code <= 0xdfff) ? String.fromCodePoint(code) : ""
}

function decode(value) {
  if (typeof value !== "string") return value
  if (!value || value.length > 65536) return null
  try { return JSON.parse(value) } catch (e) { return null }
}

// A command to run as separate arguments, never as a shell string. The daemon
// stores it as JSON text, the center as a list.
function argvOf(value) {
  var list = decode(value)
  if (!Array.isArray(list) || !list.length || list.length > 32) return null
  for (var i = 0; i < list.length; i++)
    if (typeof list[i] !== "string" || list[i].length > 4096 || list[i].indexOf("\u0000") >= 0) return null
  return list[0] && list[0].charAt(0) !== "-" ? list.slice() : null
}

function actionsOf(value) {
  var list = decode(value), out = []
  if (!Array.isArray(list)) return out
  for (var i = 0; i < list.length && out.length < 3; i++) {
    var label = plain(list[i] && list[i].label, 40), argv = argvOf(list[i] && list[i].argv)
    if (label && argv) out.push({ label: label, argv: argv })
  }
  return out
}

// The image a click would open (a screenshot), if it is in the home folder.
function pictureOf(argv, home) {
  for (var i = 1; argv && home && i < argv.length; i++) {
    var path = argv[i]
    if (path.indexOf(home + "/") === 0 && PICTURE.test(path)
        && !/\/\.{1,2}(\/|$)/.test(path) && !/[\u0000-\u001f\u007f]/.test(path)) return path
  }
  return ""
}

// One notification, from the daemon's history or the center's own file: both
// go through the same checks. null when there is nothing usable in it.
function entryOf(row, home) {
  if (!row || typeof row !== "object" || typeof row.key !== "string" || !KEY.test(row.key)) return null
  var ts = number(row.ts), closed = number(row.closed_ts)
  var summary = plain(row.summary, 300), body = plain(row.body, 1500)
  if (ts <= 0 || closed <= 0 || (!summary && !body)) return null
  var app = plain(row.app, 80), source = plain(row.source, 253)
  var argv = argvOf(row.execArgv)
  return {
    id: row.key + "@" + ts,
    key: row.key,
    ts: ts,
    closed_ts: closed,
    closed_reason: /^[a-z]{1,32}$/.test(String(row.closed_reason)) ? String(row.closed_reason) : "",
    app: app,
    source: source,
    appIcon: typeof row.appIcon === "string" && ICON.test(row.appIcon) ? row.appIcon : "",
    glyph: typeof row.glyph === "string" ? row.glyph.slice(0, 8) : "",
    urgency: row.urgency === 2 ? 2 : row.urgency === 0 ? 0 : 1,
    summary: summary,
    body: body,
    execArgv: argv,
    execActions: actionsOf(row.execActions),
    picture: pictureOf(argv, home)
  }
}

function entriesOf(list, home, max) {
  var out = [], ids = Object.create(null)
  for (var i = 0; Array.isArray(list) && i < list.length && out.length < max; i++) {
    var entry = entryOf(list[i], home)
    if (!entry || ids[entry.id]) continue
    ids[entry.id] = true
    out.push(entry)
  }
  return out
}

function parse(text) {
  var raw = String(text || "")
  if (!raw.trim() || raw.length > MAX_FILE) return null
  try { return JSON.parse(raw) } catch (e) { return null }
}

function parseHistory(text, home) { return entriesOf(parse(text), home, MAX_ENTRIES) }

// null when there is no state yet, which is how the first run is told apart.
function parseState(text, home) {
  var value = parse(text)
  if (!value || typeof value !== "object" || Array.isArray(value)) return null
  var cleared = Object.create(null)
  for (var id in value.cleared || {}) if (number(value.cleared[id]) > 0) cleared[id] = value.cleared[id]
  return { entries: entriesOf(value.entries, home, MAX_ENTRIES), cleared: cleared, seen: number(value.seen) }
}

function emptyState(now) { return { entries: [], cleared: Object.create(null), seen: now } }

function serialise(state) {
  return JSON.stringify({ version: 1, seen: state.seen, entries: state.entries, cleared: state.cleared }) + "\n"
}

// `entries` with some taken out, whose ids must not come back.
function without(state, gone, now) {
  var cleared = Object.create(null), cutoff = now - CLEARED_HOURS * 3600
  for (var id in state.cleared) if (state.cleared[id] > cutoff) cleared[id] = state.cleared[id]
  var entries = state.entries.filter(function(entry) {
    if (!gone(entry)) return true
    cleared[entry.id] = now
    return false
  })
  return { entries: entries, cleared: cleared, seen: state.seen }
}

// Adds what is new in the daemon's history, newest first. A newer version of a
// notification already here (a download's progress) takes its place. The same
// object comes back when nothing was new.
function ingest(state, history, now) {
  var known = Object.create(null), byKey = Object.create(null), changed = false
  state.entries.forEach(function(entry) { known[entry.id] = true; byKey[entry.key] = entry })
  history.forEach(function(entry) {
    if (known[entry.id] || state.cleared[entry.id]) return
    if (byKey[entry.key] && byKey[entry.key].ts >= entry.ts) return
    byKey[entry.key] = entry
    changed = true
  })
  if (!changed) return state
  var entries = Object.keys(byKey).map(function(key) { return byKey[key] })
  entries.sort(function(a, b) { return b.ts - a.ts })
  var next = { entries: entries, cleared: state.cleared, seen: state.seen }
  if (entries.length <= MAX_ENTRIES) return next
  var oldest = entries[MAX_ENTRIES - 1].ts
  return without(next, function(entry) { return entry.ts < oldest }, now)
}

function clear(state, ids, now) {
  return without(state, function(entry) { return ids.indexOf(entry.id) >= 0 }, now)
}

function clearAll(state, now) { return without(state, function() { return true }, now) }

function markSeen(state, now) { return { entries: state.entries, cleared: state.cleared, seen: now } }

// New: it left the screen since the center was last open, and not because
// you clicked it, dismissed it, or read it in its app.
function isNew(entry, seen) {
  return entry.closed_ts > seen && ["dismissed", "activated", "closed"].indexOf(entry.closed_reason) < 0
}

function newCount(state) {
  return state.entries.filter(function(entry) { return isNew(entry, state.seen) }).length
}

// Whether the sender is a named app, rather than Omarchy or a script.
function anonymous(entry) { return !entry.app || entry.app === "omarchy-action" || entry.app === "notify-send" }

// The site a browser notification came from, or "".
function siteOf(entry) {
  return entry.source !== entry.app && HOST.test(entry.source) ? entry.source : ""
}

function groupOf(entry) {
  if (siteOf(entry)) return "web:" + entry.source
  if (entry.app === "omarchy-action") return "omarchy"
  return anonymous(entry) ? "system" : "app:" + entry.app.toLowerCase()
}

// Stacks by app, the one with the newest notification first. state.entries is
// newest first already.
function groups(state) {
  var out = [], at = Object.create(null)
  state.entries.forEach(function(entry) {
    var id = groupOf(entry)
    if (at[id] === undefined) { at[id] = out.length; out.push({ id: id, entries: [] }) }
    out[at[id]].entries.push(entry)
  })
  return out
}

// What the panel lists, as ids so unchanged rows survive a change: "h:" a
// stack's header, "c:" a notification, "m:" its show more / show less line.
// shown says how many each opened stack shows; the rest show one.
function rows(stacks, shown) {
  var out = []
  stacks.forEach(function(stack) {
    out.push("h:" + stack.id)
    stack.entries.slice(0, shown[stack.id] || 1).forEach(function(entry) { out.push("c:" + entry.id) })
    if (stack.entries.length > 1) out.push("m:" + stack.id)
  })
  return out
}

// How many a stack shows after its last line is pressed.
function nextShown(total, now) { return now >= total ? 1 : now + PAGE }
