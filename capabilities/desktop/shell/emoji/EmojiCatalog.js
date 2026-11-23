// MirrorOS emoji catalog helpers. The copied English catalog stays unchanged;
// the bundled Spanish keywords (emojis-es.json, from Unicode CLDR) are appended
// per sequence, and keywords and queries are folded the same way so that
// searches ignore case and Spanish accents ("corazon" finds "corazón").

var FOLDED = {
  "á": "a", "à": "a", "â": "a", "ä": "a",
  "é": "e", "è": "e", "ê": "e", "ë": "e",
  "í": "i", "ì": "i", "î": "i", "ï": "i",
  "ó": "o", "ò": "o", "ô": "o", "ö": "o",
  "ú": "u", "ù": "u", "û": "u", "ü": "u",
  "ñ": "n", "ç": "c"
}

function fold(text) {
  return String(text || "").toLowerCase().replace(/[áàâäéèêëíìîïóòôöúùûüñç]/g, function(letter) {
    return FOLDED[letter]
  })
}

function parseKeywords(raw) {
  try {
    var data = JSON.parse(String(raw || ""))
    return Array.isArray(data) ? data : []
  } catch (e) {
    return []
  }
}

// Returns new entries with the same sequences and order; each keyword string is
// the English keywords followed by the Spanish ones, folded.
function withKeywords(emojis, extra) {
  var values = Array.isArray(emojis) ? emojis : []
  var byEmoji = {}
  var additions = Array.isArray(extra) ? extra : []
  for (var i = 0; i < additions.length; i++) {
    var item = additions[i]
    if (!item || typeof item.e !== "string" || typeof item.k !== "string") continue
    byEmoji[item.e] = byEmoji[item.e] ? byEmoji[item.e] + " " + item.k : item.k
  }
  var out = []
  for (var j = 0; j < values.length; j++) {
    var entry = values[j]
    if (!entry || !entry.e) continue
    var keywords = String(entry.k || "")
    if (Object.prototype.hasOwnProperty.call(byEmoji, entry.e)) keywords += " " + byEmoji[entry.e]
    out.push({ e: entry.e, k: fold(keywords) })
  }
  return out
}

if (typeof module !== "undefined") {
  module.exports = {
    fold: fold,
    parseKeywords: parseKeywords,
    withKeywords: withKeywords
  }
}
