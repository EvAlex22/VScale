import {createRemoteJWKSet, jwtVerify} from 'jose';
import {validateRecords} from './validation.mjs';

const keys = createRemoteJWKSet(new URL('https://www.googleapis.com/oauth2/v3/certs'));
const json = (body, status=200) => Response.json(body, {status, headers: {
  'Cache-Control':'no-store', 'X-Content-Type-Options':'nosniff'
}});
const limit = 1400000;

async function subject(request, env) {
  if (!env.GOOGLE_SERVER_CLIENT_ID) return null;
  const auth = request.headers.get('Authorization') || '';
  if (!auth.startsWith('Bearer ')) return null;
  try {
    const {payload} = await jwtVerify(auth.slice(7), keys, {
      issuer:['https://accounts.google.com','accounts.google.com'],
      audience:env.GOOGLE_SERVER_CLIENT_ID, algorithms:['RS256'],
      requiredClaims:['sub','exp','iat']
    });
    return typeof payload.sub === 'string' && payload.sub.length <= 255 ? payload.sub : null;
  } catch { return null; }
}

async function readSnapshot(db, owner) {
  const [account, rows] = await db.batch([
    db.prepare('SELECT revision FROM sync_accounts WHERE owner=?').bind(owner),
    db.prepare('SELECT id,kind,payload FROM sync_records WHERE owner=?').bind(owner)
  ]);
  return {revision:account.results[0]?.revision ?? 0,
    records:Object.fromEntries(rows.results.map(r=>[r.id,{kind:r.kind,data:JSON.parse(r.payload)}]))};
}

async function readBody(request) {
  const reader = request.body?.getReader();
  if (!reader) throw new Error('invalid');
  const parts = []; let size = 0;
  try {
    while (true) {
      const {done,value} = await reader.read();
      if (done) break;
      size += value.byteLength;
      if (size > limit) { await reader.cancel(); throw new RangeError('size'); }
      parts.push(value);
    }
  } finally { reader.releaseLock(); }
  const bytes = new Uint8Array(size); let offset=0;
  for (const part of parts) { bytes.set(part,offset); offset+=part.byteLength; }
  return JSON.parse(new TextDecoder().decode(bytes));
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (url.pathname === '/healthz' && request.method === 'GET') {
      return json({ok:true,service:'vscale-api'});
    }
    if (url.pathname !== '/v1/sync') return json({error:'not_found'},404);
    if (!['GET','PUT'].includes(request.method)) return json({error:'method'},405);
    const owner = await subject(request,env);
    if (!owner) return json({error:'unauthorized'},401);
    const db = env.DB;
    try {
      if (request.method === 'GET') return json(await readSnapshot(db,owner));
      let body;
      try { body = await readBody(request); }
      catch (e) { return json({error:'invalid_request'},e instanceof RangeError ? 413 : 400); }
      if (!Number.isSafeInteger(body?.revision) || body.revision < 0 ||
          !validateRecords(body.records)) return json({error:'invalid_records'},400);
      // The mutation marker guards every write. D1 batch is atomic; a failed
      // compare-and-set cannot delete or insert records from a newer revision.
      const mutation = crypto.randomUUID();
      const next = body.revision + 1;
      const records = JSON.stringify(body.records);
      const [init,updated] = await db.batch([
        db.prepare('INSERT OR IGNORE INTO sync_accounts(owner) VALUES(?)').bind(owner),
        db.prepare('UPDATE sync_accounts SET revision=?, mutation=? WHERE owner=? AND revision=?')
          .bind(next,mutation,owner,body.revision),
        db.prepare('DELETE FROM sync_records WHERE owner=? AND EXISTS (SELECT 1 FROM sync_accounts WHERE owner=? AND mutation=?) AND id NOT IN (SELECT key FROM json_each(?))')
          .bind(owner,owner,mutation,records),
        db.prepare(`INSERT INTO sync_records(owner,id,kind,payload)
          SELECT ?,j.key,json_extract(j.value,'$.kind'),json_extract(j.value,'$.data')
          FROM json_each(?) j WHERE EXISTS (SELECT 1 FROM sync_accounts WHERE owner=? AND mutation=?)
          ON CONFLICT(owner,id) DO UPDATE SET kind=excluded.kind,payload=excluded.payload
          WHERE sync_records.kind<>excluded.kind OR sync_records.payload<>excluded.payload`)
          .bind(owner,records,owner,mutation)
      ]);
      if (updated.meta.changes !== 1) return json({error:'revision_changed'},409);
      return json({revision:next});
    } catch {
      // Do not log tokens or medical records.
      return json({error:'unavailable'},503);
    }
  }
};
