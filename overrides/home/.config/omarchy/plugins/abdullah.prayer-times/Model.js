function dateParts(date, offset) {
  if (typeof offset === "number") {
    var local = new Date(date.getTime() + offset * 1000)
    return {year: local.getUTCFullYear(), month: local.getUTCMonth() + 1,
      day: local.getUTCDate(), hour: local.getUTCHours(), minute: local.getUTCMinutes()}
  }
  return {year: date.getFullYear(), month: date.getMonth() + 1,
    day: date.getDate(), hour: date.getHours(), minute: date.getMinutes()}
}

function dayKey(date, offset) {
  var parts = dateParts(date, offset)
  return parts.year + "-" + parts.month + "-" + parts.day
}

function timeLabel(value) {
  var parts = String(value).split(" ")[0].split(":")
  var hour = Number(parts[0])
  return (hour % 12 || 12) + ":" + parts[1] + (hour < 12 ? " AM" : " PM")
}

function display(days, now, city, error, offset) {
  var clock = dateParts(now, offset)
  var today = days.find(function(day) {
    return Number(day.date.gregorian.day) === clock.day
      && Number(day.date.gregorian.month.number) === clock.month
      && Number(day.date.gregorian.year) === clock.year
  })
  if (!today) return {text: "Prayer times", rows: [], next: "", date: "", tooltip: (city ? "Prayer times for " + city : "Detecting city by IP") + "\n" + (error || "Loading...")}
  var prayers = ["Fajr", "Dhuhr", "Asr", "Maghrib", "Isha"]
  var rows = [city + " | Hanafi", today.date.readable, ""]
  ;["Fajr", "Sunrise", "Dhuhr", "Asr", "Maghrib", "Isha"].forEach(function(name) {
    rows.push(name + "   " + timeLabel(today.timings[name]))
  })
  var minutes = clock.hour * 60 + clock.minute
  var next = prayers.find(function(name) {
    var parts = today.timings[name].split(" ")[0].split(":")
    return Number(parts[0]) * 60 + Number(parts[1]) > minutes
  })
  var label = next ? next + " " + timeLabel(today.timings[next]) : "Fajr tomorrow"
  var countdown = ""
  if (next) {
    var target = today.timings[next].split(" ")[0].split(":")
    var remaining = Number(target[0]) * 60 + Number(target[1]) - minutes
    countdown = next + " in " + (remaining >= 60 ? Math.floor(remaining / 60) + "h " : "") + (remaining % 60) + "m"
  } else {
    var tomorrowClock = dateParts(new Date(now.getTime() + 86400000), offset)
    var tomorrow = days.find(function(day) {
      return Number(day.date.gregorian.day) === tomorrowClock.day
        && Number(day.date.gregorian.month.number) === tomorrowClock.month
        && Number(day.date.gregorian.year) === tomorrowClock.year
    })
    if (tomorrow) {
      var fajr = tomorrow.timings.Fajr.split(" ")[0].split(":")
      var wait = 1440 - minutes + Number(fajr[0]) * 60 + Number(fajr[1])
      countdown = "Fajr in " + Math.floor(wait / 60) + "h " + (wait % 60) + "m"
    }
  }
  rows.push("", "Location: saved city", "Karachi calculation method | AlAdhan", "Calculated start times; mosque jamaat times may differ.")
  if (error) rows.push(error)
  return {text: label, countdown: countdown, tooltip: rows.join("\n"), next: next || "", date: today.date.readable,
    rows: ["Fajr", "Sunrise", "Dhuhr", "Asr", "Maghrib", "Isha"].map(function(name) {
      return {name: name, time: timeLabel(today.timings[name])}
    })}
}
