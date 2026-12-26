/** Build the small loading image and patch the standalone Windows PE resources.
 * Run after the standard Godot export. The .pck stays external and untouched.
 */
import { Resvg } from '@resvg/resvg-js'
import pngToIco from 'png-to-ico'
import { NtExecutable, NtExecutableResource, Resource, Data } from 'resedit'
import { readFileSync, writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
const local = name => fileURLToPath(new URL(name, import.meta.url))
const filename = process.argv[2]
if (filename === '--splash') {
  const splash = new Resvg(readFileSync(local('splash.svg')), {
    font: { loadSystemFonts: false, fontFiles: [local('../../art/NotoSansBold.ttf')] }
  })
  writeFileSync(local('../../art/splash.png'), splash.render().asPng())
  process.exit(0)
}
if (!filename || !/Aurora\.exe$/i.test(filename)) {
  throw new Error('Specify the exported Aurora.exe or --splash.')
}
const input = new Uint8Array(readFileSync(filename))
const pe = NtExecutable.from(input)
const resources = NtExecutableResource.from(pe)
const svg = readFileSync(local('../../art/aurora.svg'))
const images = [16,32,48,64,128,256].map(value =>
  new Resvg(svg,{fitTo:{mode:'width',value}}).render().asPng())
const icon = Data.IconFile.from(await pngToIco(images))
for (const group of Resource.IconGroupEntry.fromEntries(resources.entries)) {
  Resource.IconGroupEntry.replaceIconsForResource(resources.entries,
    group.id,group.lang,icon.icons.map(x=>x.data))
}
for (const version of Resource.VersionInfo.fromEntries(resources.entries)) {
  version.setFileVersion(2,1,0,0,1033)
  version.setProductVersion(2,1,0,0,1033)
  for (const locale of version.getAllLanguagesForStringValues()) {
    version.setStringValues(locale, {
      FileDescription:'Aurora · Відкрите море', OriginalFilename:'Aurora.exe',
      ProductName:'Aurora · Відкрите море', InternalName:'Aurora',
      CompanyName:'Aurora', ProductVersion:'2.1.0', FileVersion:'2.1.0'
    })
  }
  version.outputToResourceEntries(resources.entries)
}
resources.outputResource(pe)
writeFileSync(filename,Buffer.from(pe.generate()))
