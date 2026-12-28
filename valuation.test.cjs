/**
 * STRYCAP model and interface-logic regression tests.
 * Run from the repository root:
 *   node --test tests/valuation.test.cjs
 *
 * No npm packages, credentials, live API requests or database writes are needed.
 * The actual inline application script is executed in an isolated Node VM.
 * DOM elements and Supabase RPC results are mocked; this is not an E2E browser test.
 */
const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const root = path.resolve(__dirname, '..');
const candidates = [
  process.env.STRYCAP_HTML,
  path.join(root, 'strycapdealdashboardindex.html'),
  path.join(root, 'index.html'),
].filter(Boolean);
const htmlFile = candidates.find(f => fs.existsSync(f) &&
  fs.readFileSync(f, 'utf8').includes('function runStrycapValuation()') &&
  fs.readFileSync(f, 'utf8').includes('function tSim('));
if (!htmlFile) throw new Error('Updated STRYCAP HTML not found. Put strycapdealdashboardindex.html or the updated index.html in the repo root, or set STRYCAP_HTML.');
const html = fs.readFileSync(htmlFile, 'utf8');
const inlineScripts = [...html.matchAll(/<script>([\s\S]*?)<\/script>/g)];
const originalScript = inlineScripts.map(x => x[1]).find(x => x.includes('function tSim('));
assert.ok(originalScript, 'Expected analytics script');
const startup = 'setInterval(tick,30000);tick();load();';
assert.ok(originalScript.includes(startup), 'Startup pattern changed; update test harness before running.');
const script = originalScript.replace(startup, '');

function setup() {
  const nodes = new Map(), local = new Map(), rpcCalls = [];
  const node = id => {
    if (!nodes.has(id)) nodes.set(id, { value: '', textContent: '', innerHTML: '', disabled: false, firstElementChild: {} });
    return nodes.get(id);
  };
  let response = {
    data: { value: 620, low: 550, high: 700, mult_lo: 2.3, mult_hi: 2.9, base: 620, n: 5, scope: 'F1', confidence: 'Medium' },
    error: null
  };
  const sandbox = {
    document: {
      getElementById: node,
      querySelector: () => node('user'),
      evaluate: () => { throw new TypeError('Not enough arguments'); }
    },
    localStorage: { getItem: k => local.get(k) ?? null, setItem: (k, v) => local.set(k, v) },
    supabase: { createClient: () => ({
      rpc: async (name, args) => {
        rpcCalls.push({ name, args });
        if (response instanceof Error) throw response;
        return response;
      }
    }) },
    location: { hash: '#assets' },
    URL, console, TextEncoder, crypto: require('node:crypto').webcrypto,
    alert: () => {}
  };
  sandbox.window = sandbox;
  sandbox.addEventListener = () => {};
  vm.createContext(sandbox);
  vm.runInContext(script, sandbox);
  return {
    run: x => vm.runInContext(x, sandbox), node, rpcCalls,
    reply: r => { response = r; },
    fill: values => { for (const [id, value] of Object.entries(values)) node(id).value = String(value); }
  };
}

const approx = (actual, expected, tolerance = 1e-8) =>
  assert.ok(Math.abs(actual - expected) <= tolerance, `Expected ${actual} ≈ ${expected}`);

test('Comparable-percentile interpolation does not mutate inputs', () => {
  const { run } = setup();
  approx(run('pct([4,1,3,2],0.5)'), 2.5);
  approx(run('pct([4,1,3,2],0.25)'), 1.75);
  assert.equal(run('let input=[4,1,3,2];pct(input,0.5);input.join(",")'), '4,1,3,2');
});

test('DCF equals perpetual constant cash flow divided by discount rate', () => {
  const { run } = setup();
  approx(run('tDCF(100,0,0.1,0,5).ev'), 1000);
  approx(run('let d=tDCF(100,0,0.1,0,5);d.pv+d.pvt'), 1000);
});

test('Exit value applies compounding and ownership stake', () => {
  const { run } = setup();
  approx(run('tExit(300,5,5,4,25)'), 300 * 1.05 ** 5 * 4 * 0.25);
  approx(run('tExit(300,0,5,4,100)'), 1200);
});

test('Monte Carlo is reproducible for the same random seed', () => {
  const { run } = setup();
  const expr = 'JSON.stringify(tSim([{rev:100,growth:5,mult:2,stake:100,vol:25}],5,1000,0.4,42))';
  assert.equal(run(expr), run(expr));
  assert.notEqual(run(expr), run(expr.replace(',42)', ',43)')));
});

test('Zero volatility produces the deterministic modeled exit', () => {
  const { run } = setup();
  assert.equal(run('tSim([{rev:100,growth:0,mult:2,stake:100,vol:0}],5,1000,0.4,42).every(x=>x===200)'), true);
});

test('Equity comparable set excludes media, sponsorship and unverified deals', () => {
  const { run } = setup();
  run(`D.deals=[
    {deal_type:"SALE",values_agree:1,value_rev:4,revenue_m:100,stake_pct:100,price_m:400},
    {deal_type:"STAKE",values_agree:1,value_rev:4,revenue_m:100,stake_pct:25,price_m:100},
    {deal_type:"MEDIA",values_agree:1,value_rev:4,revenue_m:100,stake_pct:100,price_m:400},
    {deal_type:"SALE",values_agree:0,value_rev:4,revenue_m:100,stake_pct:100,price_m:400}
  ];`);
  assert.equal(run('tcDeals().length'), 2);
});

test('Historical replay excludes same-day and future deals, requiring prior league observations', () => {
  const { run, fill, node } = setup();
  run(`D.deals=Array.from({length:6},(_,i)=>({
    team:"Fixture "+i,league:"F1",deal_type:"SALE",announced:"202"+i+"-01-01",
    stake_pct:100,price_m:300*(3+i/2),revenue_m:300,
    implied_value_m:300*(3+i/2),value_rev:3+i/2,values_agree:1
  }))`);
  fill({'tb-min':3});
  run('runBacktest()');
  const result = node('tb-out').innerHTML;
  assert.match(result, /Fixture 3/);
  assert.match(result, /Fixture 5/);
  assert.doesNotMatch(result, /Fixture 0|Fixture 1|Fixture 2/);
  assert.match(result, /League median MAPE/);
});

test('Evaluate handler avoids the native document.evaluate name collision', async () => {
  const s = setup();
  assert.match(html, /onclick="window.runStrycapValuation\(\)"/);
  s.fill({'e-league':'F1','e-rev':240,'e-stake':100,'e-adj':0});
  await s.run('with(document){window.runStrycapValuation()}');
  assert.equal(s.rpcCalls[0].name, 'evaluate');
  assert.equal(s.rpcCalls[0].args.p_revenue, 240);
  assert.match(s.node('eout').innerHTML, /\$620M/);
  assert.equal(s.node('e-run').disabled, false);
});

test('Evaluate rejects invalid inputs and reports insufficient comparable data', async () => {
  const s = setup();
  s.fill({'e-league':'F1','e-rev':0,'e-stake':100,'e-adj':0});
  await s.run('runStrycapValuation()');
  assert.equal(s.rpcCalls.length, 0);
  assert.match(s.node('eout').textContent, /positive revenue/);
  s.fill({'e-rev':240});
  s.reply({data:{error:'Need verified deals',n:1},error:null});
  await s.run('runStrycapValuation()');
  assert.match(s.node('eout').textContent, /Need verified deals/);
  assert.equal(s.run('last'), null);
});

test('Evaluate surfaces RPC and network errors without leaving the button disabled', async () => {
  const s = setup();
  s.fill({'e-league':'F1','e-rev':240,'e-stake':100,'e-adj':0});
  s.reply({error:{message:'RPC refused'},data:null});
  await s.run('runStrycapValuation()');
  assert.match(s.node('eout').textContent, /RPC refused/);
  s.reply(new Error('Network unavailable'));
  await s.run('runStrycapValuation()');
  assert.match(s.node('eout').textContent, /Network unavailable/);
  assert.equal(s.node('e-run').disabled, false);
});

test('Research link validation rejects non-HTTP URL schemes', () => {
  const { run } = setup();
  assert.equal(run('safeURL("javascript:alert(1)")'), null);
  assert.equal(run('safeURL("https://example.com/report")'), 'https://example.com/report');
});

test('Guest access to the original Evaluate page remains restricted', () => {
  const s = setup();
  s.run('location.hash="#evaluate";render()');
  assert.match(s.node('pg').innerHTML, /MEMBERS ONLY|MEMBERS ONLY/i);
});
