/* The only bridge between the window and the main process. */
const { contextBridge, ipcRenderer } = require('electron');

const call = async (name, ...args) => {
  const r = await ipcRenderer.invoke(name, ...args);
  if (!r.ok) throw new Error(r.error);
  return r.value;
};

contextBridge.exposeInMainWorld('pb', {
  state: () => call('state'),
  ready: () => call('ready'),
  introDone: () => call('intro-done'),
  install: (slug, version) => call('install', slug, version),
  cancel: (slug) => call('cancel', slug),
  uninstall: (slug) => call('uninstall', slug),
  play: (slug) => call('play', slug),
  openFolder: (slug) => call('open-folder', slug),
  shortcut: (slug, kind, on) => call('shortcut', slug, kind, on),
  repair: (slug) => call('repair', slug),
  set: (patch) => call('set', patch),
  chooseFolder: () => call('choose-folder'),
  refresh: () => call('refresh'),
  checkAppUpdate: () => call('check-app-update'),
  applyAppUpdate: () => call('apply-app-update'),
  openExternal: (url) => call('open-external', url),
  onState: (fn) => ipcRenderer.on('state', (e, s) => fn(s)),
  onNavigate: (fn) => ipcRenderer.on('navigate', (e, n) => fn(n)),
});
