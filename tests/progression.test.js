import { describe, it, expect } from 'vitest';
import { xpForNextLevel, totalXpForLevel, param, isUnlocked } from '../src/sim/index.js';
import { addXp } from '../src/sim/progression.js';
import { newSim, player, gameData, P } from './helpers.js';

describe('PD i poziomy', () => {
  it('próg = base × poziom^exponent', () => {
    const c = gameData.progression.xpCurve;
    expect(xpForNextLevel(gameData, 1)).toBe(Math.round(c.base));
    expect(xpForNextLevel(gameData, 4)).toBe(Math.round(c.base * 4 ** c.exponent));
    expect(totalXpForLevel(gameData, 3)).toBe(xpForNextLevel(gameData, 1) + xpForNextLevel(gameData, 2));
  });

  it('awans daje punkt umiejętności i odblokowania', () => {
    const sim = newSim();
    const farm = player(sim);
    expect(isUnlocked(gameData, farm, 'market')).toBe(false);
    const events = [];
    addXp(gameData, farm, 'goalCompleted', 1, events);
    const up = events.find((e) => e.type === 'levelUp');
    expect(up.level).toBe(2);
    expect(up.unlocks.map((u) => u.id)).toContain('market');
    expect(farm.skillPoints).toBe(1);
    expect(isUnlocked(gameData, farm, 'market')).toBe(true);
  });

  it('zebrane jajka i pierwszy raz dają PD', () => {
    const sim = newSim();
    const farm = player(sim);
    const n = farm.coops[0].nest.length;
    sim.dispatch({ type: 'collectEggs', farmId: P, coopId: farm.coops[0].id });
    expect(farm.xp).toBe(n * gameData.progression.xp.eggCollected + gameData.progression.xp.firstTime);
  });
});

describe('drzewko umiejętności', () => {
  it('efekty działają jako modyfikatory parametrów', () => {
    const sim = newSim();
    const farm = player(sim);
    expect(param(gameData, farm, 'layRate', 0.8)).toBeCloseTo(0.8);
    farm.skills.push('goodLayers');
    expect(param(gameData, farm, 'layRate', 0.8)).toBeCloseTo(0.88);
    farm.skills.push('krysiaFriend');
    expect(param(gameData, farm, 'shopLimit', 10)).toBe(15);
  });

  it('wymagania: węzeł niżej musi być wykupiony, potrzebny punkt', () => {
    const sim = newSim();
    const farm = player(sim);
    expect(sim.dispatch({ type: 'learnSkill', farmId: P, skillId: 'goodLayers' }).error).toBe('noSkillPoints');
    farm.skillPoints = 2;
    expect(sim.dispatch({ type: 'learnSkill', farmId: P, skillId: 'healthyHens' }).error).toBe('skillLocked');
    expect(sim.dispatch({ type: 'learnSkill', farmId: P, skillId: 'goodLayers' }).ok).toBe(true);
    expect(sim.dispatch({ type: 'learnSkill', farmId: P, skillId: 'healthyHens' }).ok).toBe(true);
    expect(farm.skillPoints).toBe(0);
  });

  it('boty też awansują i wybierają umiejętności', () => {
    const sim = newSim();
    sim.advance(gameData.balance.time.minutesPerDay * 10);
    for (const id of ['farm2', 'farm3']) {
      const f = sim.farm(id);
      expect(f.level).toBeGreaterThan(1);
      expect(f.skills.length).toBeGreaterThan(0);
    }
  });
});

describe('poziomy trudności', () => {
  it('parametry z difficulty.json (gotówka startowa)', () => {
    for (const l of gameData.difficulty.levels) {
      const sim = newSim({ difficulty: l.id });
      expect(player(sim).cash).toBe(l.params.startCash);
    }
  });

  it('trudność można tylko obniżyć w trakcie gry', () => {
    const sim = newSim({ difficulty: 'normal' });
    expect(sim.dispatch({ type: 'setDifficulty', farmId: P, level: 'hard' }).error).toBe('onlyEasier');
    expect(sim.dispatch({ type: 'setDifficulty', farmId: P, level: 'easy' }).ok).toBe(true);
    expect(sim.state.settings.difficulty.params.bankruptcyDays).toBe(0);
  });

  it('bankructwo po N dniach na minusie', () => {
    const sim = newSim({ difficulty: 'hard' });
    const farm = player(sim);
    farm.cash = -5;
    farm.animals = [];
    sim.advance(gameData.balance.time.minutesPerDay * 4);
    expect(farm.bankrupt).toBe(true);
    expect(sim.dispatch({ type: 'buyHen', farmId: P }).error).toBe('bankrupt');
  });
});
