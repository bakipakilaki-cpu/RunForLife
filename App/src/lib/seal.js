/* Locked game files. A paid game's zip lies on the public release page, but encrypted (AES-256-GCM), so it is of
   no use without the key. The key is in the accounts database under downloads/<game>, where the rules
   (Accounts/rules/build-rules.mjs) show it only to accounts that own the game.
   File: "PBSENC1\n" + 12 bytes iv + the encrypted zip + 16 bytes tag. */
const fs = require('fs');
const crypto = require('crypto');
const { pipeline } = require('stream/promises');

const MAGIC = Buffer.from('PBSENC1\n');
const HEAD = MAGIC.length + 12, TAG = 16;

async function seal(src, dest, key) {
  const iv = crypto.randomBytes(12);
  const c = crypto.createCipheriv('aes-256-gcm', key, iv);
  fs.writeFileSync(dest, Buffer.concat([MAGIC, iv]));
  await pipeline(fs.createReadStream(src), c, fs.createWriteStream(dest, { flags: 'a' }));
  fs.appendFileSync(dest, c.getAuthTag());
}

// Unlocks src into dest. A wrong key or a changed file throws, and then dest is removed.
async function unseal(src, dest, key, signal) {
  const size = fs.statSync(src).size;
  const fh = await fs.promises.open(src, 'r');
  const head = Buffer.alloc(HEAD), tag = Buffer.alloc(TAG);
  try {
    if (size < HEAD + TAG) throw new Error('not a locked game file');
    await fh.read(head, 0, HEAD, 0);
    await fh.read(tag, 0, TAG, size - TAG);
  } finally { await fh.close(); }
  if (!head.subarray(0, MAGIC.length).equals(MAGIC)) throw new Error('not a locked game file');
  const d = crypto.createDecipheriv('aes-256-gcm', key, head.subarray(MAGIC.length));
  d.setAuthTag(tag);
  try {
    await pipeline(fs.createReadStream(src, { start: HEAD, end: size - TAG - 1 }), d, fs.createWriteStream(dest), { signal });
  } catch (e) { fs.rmSync(dest, { force: true }); throw e; }
}

module.exports = { seal, unseal };
