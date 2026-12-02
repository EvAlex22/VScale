import test from 'node:test';
import assert from 'node:assert/strict';
import {validateRecords} from './validation.mjs';
const u='a'.repeat(32), m='b'.repeat(32);
const user={kind:'users',data:{name:'Test',sex:'M',age:40,height_cm:175,activity_level:'moderate',created_at:'2026-11-30',updated_at:'2026-11-30',language:'en'}};
const measurement={kind:'measurements',data:{owner:u,weight_kg:80,measured_at:'2026-11-30',created_at:'2026-11-30'}};
test('valid family dataset',()=>assert.equal(validateRecords({[u]:user,[m]:measurement}),true));
test('orphan, bad ids, and invalid values rejected',()=>{
  assert.equal(validateRecords({[m]:measurement}),false);
  assert.equal(validateRecords({bad:user}),false);
  assert.equal(validateRecords({[u]:user,[m]:{...measurement,data:{...measurement.data,weight_kg:-1}}}),false);
});
