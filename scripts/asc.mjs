// Sets up App Store Connect for Contour. Needs Node 18 or newer and nothing else. Safe to run again: it only adds what is missing.
//   node scripts/asc.mjs check                          does the key work, does the app page exist
//   node scripts/asc.mjs appid                          registers the App ID and turns on HealthKit
//   node scripts/asc.mjs invite <email> <first> <last>  invites the tester to the team, Marketing role, Contour only
//   node scripts/asc.mjs tester <email> <first> <last>  makes the internal TestFlight group and adds the tester
//   node scripts/asc.mjs status                         lists the newest builds
// Needs: BUNDLE_ID ASC_KEY_ID ASC_ISSUER_ID ASC_KEY_FILE
import { readFileSync } from 'node:fs';
import { createPrivateKey, sign } from 'node:crypto';

const need = k => { if (!process.env[k]) stop(`${k} is not set`); return process.env[k]; };
const stop = m => { console.error(m); process.exit(1); };
const BUNDLE = need('BUNDLE_ID'), key = createPrivateKey(readFileSync(need('ASC_KEY_FILE')));
const b64 = o => Buffer.from(JSON.stringify(o)).toString('base64url');
const token = () => {
  const t = Math.floor(Date.now() / 1000), s = b64({ alg: 'ES256', kid: need('ASC_KEY_ID'), typ: 'JWT' }) + '.' + b64({ iss: need('ASC_ISSUER_ID'), iat: t, exp: t + 600, aud: 'appstoreconnect-v1' });
  return s + '.' + sign('sha256', Buffer.from(s), { key, dsaEncoding: 'ieee-p1363' }).toString('base64url');
};
const api = async (method, path, body) => {
  const r = await fetch('https://api.appstoreconnect.apple.com' + path, { method, headers: { authorization: 'Bearer ' + token(), 'content-type': 'application/json' }, body: body && JSON.stringify(body) });
  const t = await r.text(), j = t ? JSON.parse(t) : {};
  if (!r.ok) stop(`${method} ${path} answered ${r.status}\n` + (j.errors || []).map(e => `${e.title}: ${e.detail}`).join('\n'));
  return j.data;
};
const q = encodeURIComponent, person = () => { const [email, firstName, lastName] = process.argv.slice(3); if (!email || !firstName || !lastName) stop('Give the email, first name and last name'); return { email, firstName, lastName }; };
const appId = async () => (await api('GET', `/v1/bundleIds?filter[identifier]=${q(BUNDLE)}&limit=200`)).find(b => b.attributes.identifier === BUNDLE);
const app = async () => (await api('GET', `/v1/apps?filter[bundleId]=${q(BUNDLE)}`)).find(a => a.attributes.bundleId === BUNDLE);
const theApp = async () => await app() || stop(`There is no app page for ${BUNDLE} yet. Apple only allows making it on appstoreconnect.apple.com: Apps, +, New App.`);
const member = async email => (await api('GET', `/v1/users?filter[username]=${q(email)}`))[0];

const jobs = {
  async check() {
    const a = await app(), i = await appId();
    console.log('The key works.'); console.log(i ? 'App ID: ready' : 'App ID: missing, run "appid"'); console.log(a ? `App page: ready (${a.attributes.name})` : 'App page: missing, make it on appstoreconnect.apple.com');
  },
  async appid() {
    let i = await appId();
    if (!i) { i = await api('POST', '/v1/bundleIds', { data: { type: 'bundleIds', attributes: { identifier: BUNDLE, name: 'Contour', platform: 'IOS' } } }); console.log('App ID made: ' + BUNDLE); }
    const has = await api('GET', `/v1/bundleIds/${i.id}/bundleIdCapabilities`);
    if (!has.some(c => c.attributes.capabilityType === 'HEALTHKIT')) await api('POST', '/v1/bundleIdCapabilities', { data: { type: 'bundleIdCapabilities', attributes: { capabilityType: 'HEALTHKIT' }, relationships: { bundleId: { data: { type: 'bundleIds', id: i.id } } } } });
    console.log('HealthKit is on.');
  },
  async invite() {
    const p = person(), a = await theApp();
    if (await member(p.email)) return console.log('Already on the team.');
    if ((await api('GET', `/v1/userInvitations?filter[email]=${q(p.email)}`)).length) return console.log('Already invited. They still have to accept the email from Apple.');
    await api('POST', '/v1/userInvitations', { data: { type: 'userInvitations', attributes: { ...p, roles: ['MARKETING'], allAppsVisible: false, provisioningAllowed: false }, relationships: { visibleApps: { data: [{ type: 'apps', id: a.id }] } } } });
    console.log('Invited. They have to accept the email from Apple before "tester" works.');
  },
  async tester() {
    const p = person(), a = await theApp();
    if (!await member(p.email)) stop('They are not on the team yet. Run "invite", and wait until they accept the email from Apple.');
    let g = (await api('GET', `/v1/betaGroups?filter[app]=${a.id}&filter[isInternalGroup]=true`)).find(x => x.attributes.name === 'Contour');
    g ||= await api('POST', '/v1/betaGroups', { data: { type: 'betaGroups', attributes: { name: 'Contour', isInternalGroup: true, hasAccessToAllBuilds: true }, relationships: { app: { data: { type: 'apps', id: a.id } } } } });
    if ((await api('GET', `/v1/betaTesters?filter[betaGroups]=${g.id}&filter[email]=${q(p.email)}`)).length) return console.log('Already in the group.');
    await api('POST', '/v1/betaTesters', { data: { type: 'betaTesters', attributes: p, relationships: { betaGroups: { data: [{ type: 'betaGroups', id: g.id }] } } } });
    console.log('Added. Every build that finishes processing goes to them automatically.');
  },
  async status() {
    const a = await theApp(), L = await api('GET', `/v1/builds?filter[app]=${a.id}&sort=-uploadedDate&limit=5`);
    if (!L.length) console.log('No builds yet. A new upload can take a few minutes to appear.');
    for (const b of L) console.log(`${b.attributes.version}  ${b.attributes.processingState}  expires ${b.attributes.expirationDate || '?'}`);
  }
};
const job = jobs[process.argv[2]]; if (!job) stop('Use: check, appid, invite, tester or status'); await job();
