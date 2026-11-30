const kinds = new Set(['users','measurements','goals','fasting_sessions']);
const uuid = /^[0-9a-f]{32}$/;
const finite = v => typeof v === 'number' && Number.isFinite(v);
const str = v => typeof v === 'string' && v.length > 0;
const obj = v => v !== null && typeof v === 'object' && !Array.isArray(v);
export function validateRecords(records) {
  if (!obj(records) || Object.keys(records).length > 10000) return false;
  for (const [id,record] of Object.entries(records)) {
    if (!uuid.test(id) || !obj(record) || !kinds.has(record.kind) || !obj(record.data)) return false;
    const d = record.data;
    if (Object.values(d).some(v=>v!==null && !['string','number','boolean'].includes(typeof v))) return false;
    if (record.kind === 'users') {
      if (!str(d.name) || !['M','F'].includes(d.sex) || !Number.isInteger(d.age) ||
          d.age < 0 || !finite(d.height_cm) || d.height_cm <= 0 ||
          !str(d.activity_level) || !str(d.created_at) || !str(d.updated_at) || !str(d.language)) return false;
    } else {
      if (typeof d.owner !== 'string' || !uuid.test(d.owner) || records[d.owner]?.kind !== 'users') return false;
      if (record.kind === 'measurements' &&
          (!finite(d.weight_kg) || d.weight_kg <= 0 || !str(d.measured_at) || !str(d.created_at))) return false;
      if (record.kind === 'goals' &&
          (!str(d.metric) || !finite(d.target_value) || !str(d.created_at))) return false;
      if (record.kind === 'fasting_sessions' &&
          (!str(d.protocol) || !str(d.started_at) || !finite(d.target_hours) || ![0,1].includes(d.completed))) return false;
    }
  }
  return true;
}
