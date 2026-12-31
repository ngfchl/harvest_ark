// Run platform-independent ArkTS models directly. No npm install, no network or device access.
const fs = require('node:fs')
const path = require('node:path')
const sdk = process.env.DEVECO_SDK_HOME || '/Applications/DevEco-Studio.app/Contents/sdk'
const ts = require(path.join(sdk, '../tools/hvigor/hvigor/node_modules/typescript'))
const Module = require('node:module')
const originalLoad = Module._load
Module._load = function(request, parent, isMain) {
  if (request === '@kit.ArkTS') return {
    url: { URL: { parseURL: (value, base) => new URL(value, base) } },
    util: { TextDecoder: { create: encoding => {
      const decoder = new TextDecoder(encoding)
      return { decodeToString: (bytes, options) => decoder.decode(bytes, options) }
    } } }
  }
  return originalLoad.call(this, request, parent, isMain)
}
require.extensions['.ets'] = (module, file) => {
  const script = ts.transpileModule(fs.readFileSync(file, 'utf8'), {
    compilerOptions: { target: ts.ScriptTarget.ES2020, module: ts.ModuleKind.CommonJS },
    fileName: file.replace(/\.ets$/, '.ts')
  })
  module._compile(script.outputText, file)
}
module.exports = name => require('../entry/src/main/ets/model/' + name + '.ets')
