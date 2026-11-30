function filter(entries, query, grouped) {
  var needle = String(query || "").trim().toLowerCase()
  var result = []
  for (var i = 0; i < entries.length; i++) {
    var row = entries[i]
    if (!needle || [row.app, row.summary, row.body].join(" ").toLowerCase().indexOf(needle) >= 0)
      result.push({ app: row.app, summary: row.summary, body: row.body, timestamp: row.timestamp, groupHeading: "" })
  }
  if (grouped) {
    var latest = Object.create(null)
    var counts = Object.create(null)
    for (var j = 0; j < result.length; j++) {
      var app = result[j].app
      latest[app] = Math.max(latest[app] || 0, result[j].timestamp)
      counts[app] = (counts[app] || 0) + 1
    }
    result.sort(function(a, b) { return latest[b.app] - latest[a.app] || a.app.localeCompare(b.app) || b.timestamp - a.timestamp })
    for (var k = 0; k < result.length; k++)
      if (k === 0 || result[k - 1].app !== result[k].app) result[k].groupHeading = result[k].app + " · " + counts[result[k].app]
  }
  return result
}
