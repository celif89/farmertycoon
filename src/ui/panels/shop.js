// Sklep „U Krysi”: skup jajek (stała cena, dzienny limit), pasza, kury, kogut, narzędzia i ulepszenia.
import { el, setText } from '../dom.js';
import { section, btn } from '../windows.js';
import { zl, nEggs, nBags } from '../texts.js';
import { getPrice, shopEggRoom, shopFarmLimit, totalCapacity, isUnlocked, unlockLevel, coopHasRoom } from '../../sim/index.js';

const UPGRADES = ['candler', 'fenceUpgrade', 'vaccination', 'incubator'];

export function shopPanel(game) {
  const gossip = el('div', { class: 'gossip' });
  const cash = el('b');
  const eggInfo = el('div');
  const limitInfo = el('div', { class: 'note' });
  const sell1 = btn('Sprzedaj 1', () => game.dispatch({ type: 'sell', place: 'shop', item: 'egg', qty: 1 }));
  const sell5 = btn('Sprzedaj 5', () => game.dispatch({ type: 'sell', place: 'shop', item: 'egg', qty: 5 }));
  const sellMax = btn('Sprzedaj ile weźmie', () => game.dispatch({ type: 'sell', place: 'shop', item: 'egg', qty: Math.max(1, Math.min(game.player.inventory.egg, shopEggRoom(game.sim.state, game.data, game.player))) }), 'btn-primary');
  const specialInfo = el('div', { class: 'note' });
  const sellPremium = btn('', () => {
    const f = game.player;
    const left = game.data.balance.shop.premiumEggDailyLimit - (game.sim.state.market.shop.premiumByFarm?.[f.id] ?? 0);
    game.dispatch({ type: 'sell', place: 'shop', item: 'eggPremium', qty: Math.max(1, Math.min(f.inventory.eggPremium, left)) });
  });
  const sellGolden = btn('', () => game.dispatch({ type: 'sell', place: 'shop', item: 'eggGolden', qty: 1 }));
  const specialRow = el('div', { class: 'row buttons' }, sellPremium, sellGolden);
  const feedInfo = el('div');
  const buy1 = btn('Kup 1 worek', () => game.dispatch({ type: 'buy', item: 'feed', qty: 1 }), 'btn-primary');
  const buy5 = btn('Kup 5 worków', () => game.dispatch({ type: 'buy', item: 'feed', qty: 5 }));
  const creditNote = el('div', { class: 'note' });
  const henInfo = el('div');
  const buyHen = btn('🐣 Kup kurę', () => game.dispatch({ type: 'buyHen' }), 'btn-primary');
  const buyRooster = btn('🐓 Kup koguta', () => game.dispatch({ type: 'buyRooster' }));
  const upgradeRows = UPGRADES.map((item) => {
    const name = el('b');
    const desc = el('div', { class: 'note' });
    const b = btn('', () => game.dispatch({ type: 'buyUpgrade', item }));
    const row = el('div', { class: 'upgrade-row' }, el('div', { class: 'upgrade-text' }, name, desc), b);
    return { item, row, name, desc, b };
  });

  const body = el('div', {},
    gossip,
    el('div', { class: 'wallet' }, '💰 Twoja gotówka: ', cash),
    section('🥚 Skup jajek', eggInfo, limitInfo, el('div', { class: 'row buttons' }, sell1, sell5, sellMax), specialInfo, specialRow),
    section('🌾 Pasza dla kur', feedInfo, el('div', { class: 'row buttons' }, buy1, buy5), creditNote),
    section('🐔 Kury i koguty', henInfo, el('div', { class: 'row buttons' }, buyHen, buyRooster)),
    section('🧰 Narzędzia i ulepszenia', ...upgradeRows.map((u) => u.row)),
    el('p', { class: 'note' }, 'Stare kury („na rosół”), zbędne koguty i pisklęta sprzedasz w oknie kurnika. Kury rasowe najlepiej sprzedać kolekcjonerowi.'),
  );

  return {
    kind: 'shop',
    title: '🏪 Sklep spożywczy „U Krysi”',
    className: 'shop-window',
    body,
    refresh({ state, data }) {
      const farm = game.player;
      const lines = state.gossip?.lines ?? [];
      setText(gossip, lines.length ? `„${lines.join(' ')}” – pani Krysia` : '„Dzień dobry, sąsiedzie! Co dziś podać?” – pani Krysia');
      setText(cash, zl(farm.cash));
      const eggPrice = getPrice(state, data, 'shop', 'egg', farm.id, 'sell');
      const eggs = farm.inventory.egg;
      const room = shopEggRoom(state, data, farm);
      setText(eggInfo, `Krysia płaci ${zl(eggPrice)} za jajko (sama sprzedaje je po ${zl(data.balance.shop.villagerEggPrice)}). Masz: ${nEggs(eggs)}.`);
      const globalLeft = data.balance.shop.eggDailyLimit - state.market.shop.eggsBoughtToday;
      setText(limitInfo, room > 0 ? `Dziś weźmie od ciebie jeszcze ${nEggs(room)} (twój limit: ${shopFarmLimit(data, farm)}/dzień, we wsi zostało ${globalLeft}). Kto pierwszy, ten lepszy!` : 'Krysia ma już dość jajek na dziś. Wróć jutro rano albo idź na targ.');
      limitInfo.classList.toggle('warn', room === 0);
      sell1.disabled = eggs < 1 || room < 1;
      sell5.disabled = eggs < 5 || room < 5;
      sellMax.disabled = eggs < 1 || room < 1;
      setText(sellMax, room > 0 && eggs > 0 ? `Sprzedaj ${Math.min(eggs, room)} → ${zl(Math.min(eggs, room) * eggPrice)}` : 'Sprzedaj ile weźmie');
      const prem = farm.inventory.eggPremium ?? 0;
      const gold = farm.inventory.eggGolden ?? 0;
      const premLeft = data.balance.shop.premiumEggDailyLimit - (state.market.shop.premiumByFarm?.[farm.id] ?? 0);
      const pPrice = getPrice(state, data, 'shop', 'eggPremium', farm.id, 'sell');
      const gPrice = getPrice(state, data, 'shop', 'eggGolden', farm.id, 'sell');
      setText(specialInfo, prem || gold ? `Jajka rasowe ✨: ${prem} szt. po ${zl(pPrice)} (dziś jeszcze ${Math.max(0, premLeft)}). Złote 🌟: ${gold} szt. po ${zl(gPrice)}.` : '');
      specialRow.style.display = prem || gold ? '' : 'none';
      sellPremium.style.display = prem ? '' : 'none';
      sellPremium.disabled = premLeft <= 0;
      setText(sellPremium, `✨ Sprzedaj rasowe (${Math.min(prem, Math.max(0, premLeft))})`);
      sellGolden.style.display = gold ? '' : 'none';
      setText(sellGolden, `🌟 Sprzedaj złote (${zl(gPrice)})`);
      const feedPrice = getPrice(state, data, 'shop', 'feed', farm.id, 'buy');
      setText(feedInfo, `Worek paszy: ${zl(feedPrice)} (${data.balance.feed.portionsPerBag} porcji). Masz: ${nBags(farm.inventory.feed)}.`);
      const credit = data.balance.shop.creditLimit;
      buy1.disabled = farm.cash - feedPrice < credit;
      buy5.disabled = farm.cash - feedPrice * 5 < credit;
      setText(creditNote, farm.cash < 0 ? `📒 Kupujesz „na zeszyt” – jesteś winien Krysi ${zl(-farm.cash)}. Długo na minusie = ryzyko bankructwa!` : `Paszę można wziąć „na zeszyt” (do ${zl(-credit)} długu).`);
      creditNote.classList.toggle('warn', farm.cash < 0);
      const henPrice = getPrice(state, data, 'shop', 'hen', farm.id, 'buy');
      const cap = totalCapacity(farm, data);
      const adults = farm.animals.filter((a) => a.stage === 'adult' && a.sex === 'hen').length;
      const full = !farm.coops.some((c) => coopHasRoom(farm, c, data));
      setText(henInfo, `Młoda kura nioska: ${zl(henPrice)}. W kurnikach: ${adults}/${cap}.` + (full ? ' Brak miejsca – rozbuduj kurnik!' : ''));
      buyHen.disabled = full || farm.cash < henPrice;
      const rPrice = getPrice(state, data, 'shop', 'rooster', farm.id, 'buy');
      const rOk = isUnlocked(data, farm, 'rooster');
      buyRooster.disabled = !rOk || farm.cash < rPrice;
      setText(buyRooster, rOk ? `🐓 Kup koguta (${zl(rPrice)})` : `🔒 Kogut od poziomu ${unlockLevel(data, 'rooster')}`);
      for (const u of upgradeRows) {
        const def = data.items[u.item];
        const price = getPrice(state, data, 'shop', u.item, farm.id, 'buy');
        const unlocked = isUnlocked(data, farm, def.unlock);
        const owned = u.item === 'vaccination' ? farm.vaccinatedUntil > state.time.minute : farm.upgrades[u.item];
        setText(u.name, `${def.icon} ${def.name}`);
        setText(u.desc, def.desc + (u.item === 'vaccination' && owned ? ` Ważne jeszcze ${Math.ceil((farm.vaccinatedUntil - state.time.minute) / 1440)} dni.` : ''));
        u.row.classList.toggle('locked', !unlocked);
        u.b.disabled = !unlocked || owned || farm.cash < price;
        setText(u.b, owned ? '✔ masz' : unlocked ? `Kup (${zl(price)})` : `🔒 od poziomu ${unlockLevel(data, def.unlock)}`);
      }
    },
  };
}
