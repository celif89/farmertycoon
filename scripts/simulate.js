// Symulacja bez grafiki: `npm run sim` (opcjonalnie: `npm run sim -- --days 60 --seed 7`).
// Gra sama gra prostą strategią i wypisuje podsumowanie. Służy do szybkiego testu balansu.
import { Simulation, basicFarmerStrategy, totalCapacity } from '../src/sim/index.js';

const args = process.argv.slice(2);
const argValue = (name, fallback) => {
  const i = args.indexOf(`--${name}`);
  return i >= 0 && args[i + 1] !== undefined ? args[i + 1] : fallback;
};
const days = Number(argValue('days', 30));
const seed = argValue('seed', undefined);
const decisionHour = 9; // o której godzinie gospodarz „obchodzi” gospodarstwo
const eveningHour = 18; // drugi obchód – zbieranie jajek przed nocą

const sim = Simulation.newGame(seed !== undefined ? { seed: Number.isNaN(Number(seed)) ? seed : Number(seed) } : {});
const { data } = sim;
const failures = {};
let goalDay = null;
sim.on('goalCompleted', (e) => { goalDay ??= sim.day; console.log(`🎉 Dzień ${sim.day}: cel „${e.title}” osiągnięty!`); });

const fmt = (n) => n.toFixed(2).padStart(8);
console.log(`\n🐔 Symulacja ${days} dni gry (ziarno: ${sim.state.seed})\n`);
console.log(' dzień |  gotówka | kury | pasza(w) | karmnik | jajka zniesione/sprzedane');
console.log('-------+----------+------+----------+---------+--------------------------');

const endMinute = sim.state.time.minute + days * data.balance.time.minutesPerDay;
while (sim.state.time.minute < endMinute) {
  const hour = sim.hour;
  if (sim.state.time.minute % 60 === 0 && (hour === decisionHour || hour === eveningHour)) {
    for (const cmd of basicFarmerStrategy(sim.state, data)) {
      const r = sim.dispatch(cmd);
      if (!r.ok) failures[`${cmd.type}:${r.error}`] = (failures[`${cmd.type}:${r.error}`] ?? 0) + 1;
    }
  }
  sim.step();
  if (sim.state.time.minute % data.balance.time.minutesPerDay === 0) {
    const s = sim.state;
    console.log(`  ${String(sim.day - 1).padStart(4)} | ${fmt(s.player.cash)} | ${String(s.hens.length).padStart(2)}/${totalCapacity(s, data)} | ${String(s.player.inventory.feed).padStart(8)} | ${String(s.coops[0].feeder).padStart(7)} | ${s.stats.eggsLaid} / ${s.stats.eggsSold}`);
  }
}

const s = sim.state;
const sad = s.hens.filter((h) => h.hungryDays >= data.balance.hens.sadAfterHungryDays).length;
console.log('\n📊 PODSUMOWANIE');
console.log(`  Gotówka:            ${s.player.cash.toFixed(2)} zł`);
console.log(`  Kury:               ${s.hens.length} (${s.hens.map((h) => h.name).join(', ')})`);
console.log(`  Smutne kury:        ${sad}`);
console.log(`  Jajka zniesione:    ${s.stats.eggsLaid}`);
console.log(`  Jajka zebrane:      ${s.stats.eggsCollected}`);
console.log(`  Jajka sprzedane:    ${s.stats.eggsSold}`);
console.log(`  Jajka zepsute:      ${s.stats.eggsSpoiled}`);
console.log(`  Jajka w magazynie:  ${s.player.inventory.egg}`);
console.log(`  Worki paszy:        ${s.player.inventory.feed} (+${s.coops[0].feeder} porcji w karmniku)`);
console.log(`  Zarobione / wydane: ${s.stats.moneyEarned.toFixed(2)} zł / ${s.stats.moneySpent.toFixed(2)} zł`);
console.log(`  Cel „6 kur”:        ${goalDay ? `osiągnięty w dniu ${goalDay}` : 'nieosiągnięty'}`);
const eggsPerHenDay = s.stats.eggsLaid / Math.max(1, days);
console.log(`  Średnio jajek/dzień: ${eggsPerHenDay.toFixed(2)}`);
if (Object.keys(failures).length) console.log('  Odrzucone polecenia:', failures);
console.log('');
