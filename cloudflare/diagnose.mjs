import {readFileSync} from 'node:fs';
const c=JSON.parse(readFileSync('config.json','utf8'));
const token=process.env.CLOUDFLARE_API_TOKEN;
const base='https://api.cloudflare.com/client/v4';
const root='/accounts/'+c.account_id;
async function check(label,path,method='GET',body) {
  try {
    const response=await fetch(base+path,{method,headers:{Authorization:'Bearer '+token,'Content-Type':'application/json'},...(body?{body:JSON.stringify(body)}:{})});
    const result=await response.json();
    const codes=(result.errors??[]).map(e=>e.code).join(',');
    const ok=response.ok && result.success===true;
    console.log(label+': HTTP '+response.status+', success='+ok+(codes?', error codes='+codes:''));
    return {ok,result};
  } catch { console.log(label+': request failed'); return {ok:false}; }
}
const user=await check('User token verification','/user/tokens/verify');
const account=await check('Account token verification',root+'/tokens/verify');
if(user.ok || account.ok) {
  const status=(user.ok?user:account).result.result?.status;
  console.log('Token status: '+(status==='active'?'active':'not active or unknown'));
}
const db=await check('D1 database metadata',root+'/d1/database/'+c.database_id);
if(db.ok) console.log('Configured database name matches: '+(db.result.result?.name===c.database_name));
const query=await check('D1 SELECT 1',root+'/d1/database/'+c.database_id+'/query','POST',{sql:'SELECT 1 AS ok'});
if(!query.ok) process.exitCode=1;
