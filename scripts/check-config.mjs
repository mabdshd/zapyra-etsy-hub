import {loadEnv} from 'vite';
const env=loadEnv('production',process.cwd(),'VITE_');
const url=env.VITE_SUPABASE_URL?.trim()||'';
const key=env.VITE_SUPABASE_PUBLISHABLE_KEY?.trim()||'';
let validKey=/^sb_publishable_[A-Za-z0-9_-]{12,}$/.test(key);
if(!validKey){try{validKey=JSON.parse(Buffer.from(key.split('.')[1],'base64url').toString()).role==='anon'}catch{}}
if(!/^https:\/\/[a-z0-9-]+\.supabase\.co\/?$/i.test(url)||!validKey){console.error('Production build blocked: configure VITE_SUPABASE_URL and VITE_SUPABASE_PUBLISHABLE_KEY with the Supabase project URL and publishable/anon key. Never use a service role or secret key.');process.exit(1)}
console.log('Build configuration format verified (not a live connection test).');
