/* Test copies of the app with one unpublished game inside, to try it with a friend before a release.
     node scripts/build-test.js <mac|win|linux>      (the exported game must be in dist-test/game/<os>)
   The result is "PB Studios Test": it does not touch the real PB Studios app. Nothing is published. */
const fs = require('fs');
const path = require('path');
const { execFileSync } = require('child_process');

const os = process.argv[2];
const root = path.join(__dirname, '..');
const pkg = require('../package.json');
const game = require('../test-build/game.json');
const version = /config\/version="([^"]+)"/.exec(fs.readFileSync(path.join(root, '..', 'Impostor In The Sky', 'project.godot'), 'utf8'))[1];
const out = path.join('dist-test', os);
fs.rmSync(path.join(root, out), { recursive: true, force: true });

const c = JSON.parse(JSON.stringify(pkg.build));
delete c.protocols; delete c.publish;
Object.assign(c, {
  appId: 'rs.pbstudios.app.test', productName: 'PB Studios Test', publish: null,
  directories: { output: out, buildResources: 'build' },
  files: [...c.files, { from: 'test-build', to: 'src/renderer/assets', filter: ['logo.svg'] }, { from: '../Impostor In The Sky/assets/ui', to: 'src/renderer/assets', filter: ['harbor.svg'] }],
  extraResources: [{ from: `dist-test/game/${os}`, to: 'game' }],
  extraMetadata: { name: 'pbstudios-app-test', productName: 'PB Studios Test', version: `${pkg.version}-test.1`, pbsTest: { version, game } },
});
Object.assign(c.mac, { hardenedRuntime: false, identity: null, target: [{ target: 'dir', arch: ['arm64'] }] });
c.win.artifactName = 'PB-Studios-Test-Windows.${ext}';
c.nsis = { ...c.nsis, shortcutName: 'PB Studios Test' };
Object.assign(c.linux, { artifactName: 'PB-Studios-Test-Linux.${ext}', executableName: 'pbstudios-test', target: [{ target: 'AppImage', arch: ['x64'] }] });
c.linux.desktop = { entry: { StartupWMClass: 'PB Studios Test' } };
if (process.env.ELECTRON_ZIPS) c.electronDist = process.env.ELECTRON_ZIPS;      // use files that are already here

const file = path.join(root, 'dist-test', `builder-${os}.json`);
fs.writeFileSync(file, JSON.stringify(c, null, 2));
execFileSync('npx', ['electron-builder', `--${os}`, os === 'mac' ? '--arm64' : '--x64', '--publish', 'never', '--config', file], { cwd: root, stdio: 'inherit', env: { ...process.env, CSC_IDENTITY_AUTO_DISCOVERY: 'false' } });
if (os === 'mac') {      // signed for "this computer built it": without this macOS calls the copy damaged
  const a = path.join(root, out, 'mac-arm64', 'PB Studios Test.app');
  execFileSync('codesign', ['--force', '--deep', '--preserve-metadata=entitlements', '--sign', '-', a], { stdio: 'inherit' });
  execFileSync('codesign', ['--verify', '--deep', '--strict', a], { stdio: 'inherit' });
}
