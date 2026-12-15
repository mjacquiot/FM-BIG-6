import test from 'node:test';
import assert from 'node:assert/strict';
import {
  simulateRealProgression,
  calculateWarPoints,
  getAvancementRanking,
  getGeneralRealRanking,
  getGeneralRawRanking,
  getOrdreAscensionWithElus
} from '../rankingEngine.js';

function makePlayer(overrides = {}) {
  return {
    id: overrides.id || 'p-' + Math.random().toString(36).slice(2, 8),
    pseudo: overrides.pseudo || 'Joueur',
    created_at: overrides.created_at || '2026-10-01T00:00:00Z',
    available_slots: [],
    skills_tickets: 0,
    skills_ascension: 0,
    skills_ascension_level: 0,
    skills_tech_level: 0,
    eggs_count: 0,
    eggs_ascension: 0,
    eggs_ascension_level: 0,
    eggs_tech_level: 0,
    eggs_fusions: 0,
    mount_keys: 0,
    mount_ascension: 0,
    mount_ascension_level: 0,
    mount_tech_level: 0,
    mount_fusions: 0,
    forge_hammers: 0,
    forge_ascension: 0,
    forge_ascension_level: 0,
    forge_tech_level: 0,
    ...overrides
  };
}

test('simulateRealProgression gère les paliers 0-100, seuil rush 30/100 et 101-150', () => {
  // Tech 5 monture: 50160 clés pour 100 niveaux (501.6 / niv)
  const simStd = simulateRealProgression('mount', 0, 0, 5, 50160, false);
  assert.equal(simStd.finalAscension, 1);
  assert.equal(simStd.finalLevel, 0);
  assert.equal(simStd.levelsGained, 100);
  assert.equal(simStd.invocationsGained, 2000);

  // Règle rush: si seulement 10000 clés au départ d'une nouvelle ascension (< 30 niv = 15048), arrêt à 0
  const simRushBlocked = simulateRealProgression('mount', 1, 0, 5, 10000, true);
  assert.equal(simRushBlocked.levelsGained, 0);

  // Asc 3, Niv 100 -> 150 : libre sans seuil 30/100 et plafonné à 150
  const simLate = simulateRealProgression('mount', 3, 109, 4, 1000000, true);
  assert.equal(simLate.finalAscension, 3);
  assert.equal(simLate.finalLevel, 150);
  assert.equal(simLate.isMaxed, true);

  // Forge : pas de simulation de dépense, bornée à 35
  const simForge = simulateRealProgression('forge', 3, 40, 0, 50000, false);
  assert.equal(simForge.finalAscension, 3);
  assert.equal(simForge.finalLevel, 35);
  assert.equal(simForge.isMaxed, true);
});

test('calculateWarPoints calcule correctement compétences, œufs et monture jusqu à 10k fusions', () => {
  assert.equal(calculateWarPoints('skills', 10, 0, 1100), 1100 * 175);
  assert.equal(calculateWarPoints('eggs', 0, 150, 230), (150 * 2250) + (230 * 2250));
  assert.equal(calculateWarPoints('mount', 0, 2700, 280), (2700 * 1080) + (280 * 1080 * 2));
  assert.equal(calculateWarPoints('mount', 0, 10000, 0), 10000 * 1080);
});

test('getOrdreAscensionWithElus inclut les Élus Asc. 3 (100-149 et 150 avec fusions) et relègue 150 sans fusions', () => {
  const players = [
    makePlayer({
      id: '1',
      pseudo: 'Equinoxe',
      mount_ascension: 3,
      mount_ascension_level: 109,
      mount_keys: 6000,
      mount_tech_level: 4,
      mount_fusions: 2700,
      available_slots: ['rush', 'asc_mount']
    }),
    makePlayer({
      id: '2',
      pseudo: 'IRONWAR',
      mount_ascension: 3,
      mount_ascension_level: 104,
      mount_keys: 28000,
      mount_tech_level: 5,
      mount_fusions: 2000,
      available_slots: ['rush', 'asc_mount']
    }),
    makePlayer({
      id: '3',
      pseudo: 'Zelys',
      mount_ascension: 3,
      mount_ascension_level: 113,
      mount_keys: 9000,
      mount_tech_level: 4,
      mount_fusions: 2000,
      available_slots: ['rush', 'asc_skills']
    }),
    makePlayer({
      id: '4',
      pseudo: 'MaxedWithFusions',
      mount_ascension: 3,
      mount_ascension_level: 150,
      mount_keys: 0,
      mount_tech_level: 5,
      mount_fusions: 2700,
      available_slots: ['asc_mount']
    }),
    makePlayer({
      id: '5',
      pseudo: 'MaxedNoFusions',
      mount_ascension: 3,
      mount_ascension_level: 150,
      mount_keys: 0,
      mount_tech_level: 5,
      mount_fusions: 0,
      available_slots: ['asc_mount']
    })
  ];

  const { elus, suite, allSorted } = getOrdreAscensionWithElus(players, 'mount');
  const eluNames = elus.map(p => p.pseudo);

  assert.deepEqual(eluNames, ['IRONWAR', 'Equinoxe', 'MaxedWithFusions']);
  assert.equal(elus[1].isElu, true);
  assert.equal(elus[1].isPostAscension, true);
  assert.equal(elus[2].isMaxed, true);
  assert.equal(elus[2].isFullyBlocked, false);

  assert.equal(suite.length, 2);
  assert.equal(suite[0].pseudo, 'Zelys');
  assert.equal(suite[0].isElu, false);
  assert.equal(suite[1].pseudo, 'MaxedNoFusions');
  assert.equal(suite[1].isFullyBlocked, true);
  assert.equal(allSorted[allSorted.length - 1].pseudo, 'MaxedNoFusions');
});

test('getAvancementRanking, getGeneralRealRanking et getGeneralRawRanking produisent des rangs cohérents', () => {
  const players = [
    makePlayer({
      id: 'a',
      pseudo: 'Alpha',
      skills_ascension: 2, skills_ascension_level: 50, skills_tickets: 300000, skills_tech_level: 5,
      eggs_ascension: 2, eggs_ascension_level: 50, eggs_count: 100000, eggs_tech_level: 5,
      mount_ascension: 2, mount_ascension_level: 50, mount_keys: 50000, mount_tech_level: 5,
      forge_ascension: 2, forge_ascension_level: 20, forge_hammers: 10000
    }),
    makePlayer({
      id: 'b',
      pseudo: 'Beta',
      skills_ascension: 1, skills_ascension_level: 10, skills_tickets: 1000, skills_tech_level: 1,
      eggs_ascension: 1, eggs_ascension_level: 10, eggs_count: 1000, eggs_tech_level: 1,
      mount_ascension: 1, mount_ascension_level: 10, mount_keys: 1000, mount_tech_level: 1,
      forge_ascension: 1, forge_ascension_level: 10, forge_hammers: 1000
    })
  ];

  const av = getAvancementRanking(players, 'skills', true, 50);
  assert.equal(av[0].pseudo, 'Alpha');
  assert.equal(av[0].rank, 1);
  assert.ok(av[0].sim.finalAscension >= 3);

  const realGen = getGeneralRealRanking(players, 50);
  assert.equal(realGen[0].pseudo, 'Alpha');
  assert.equal(realGen[0].totalScore, 4);
  assert.ok(realGen[0].simSkills);
  assert.ok(realGen[0].simEggs);
  assert.ok(realGen[0].simMount);

  const rawGen = getGeneralRawRanking(players, 50);
  assert.equal(rawGen[0].pseudo, 'Alpha');
  assert.equal(rawGen[0].totalScore, 4);
});
