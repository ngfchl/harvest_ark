// Load the real ArkTS service with an in-memory transport. No request can reach a downloader.
const Module = require('node:module')
require('./ark-models.cjs')
module.exports = (service, Http, HttpError = Error) => {
  const original = Module._load
  Module._load = function(request, parent, main) {
    if (request === './Http' && parent.filename.endsWith('/' + service + '.ets')) return { Http, HttpError }
    return original.call(this, request, parent, main)
  }
  try {
    const file = require.resolve('../entry/src/main/ets/common/' + service + '.ets')
    delete require.cache[file]
    return require(file)[service]
  } finally {
    Module._load = original
  }
}
