import heroesJson from '../../../assets/sprites/heroes/heroes.json';
import { parseHeroesManifest } from './parseHeroes';
import type { HeroDefinition, HeroId, HeroManifestEntry, HeroesManifest } from './heroTypes';

/** The validated contents of assets/sprites/heroes/heroes.json. */
export const HEROES_MANIFEST: HeroesManifest = parseHeroesManifest(heroesJson);

/** Strip art-only fields to get the pure gameplay definition. */
export function toHeroDefinition(entry: HeroManifestEntry): HeroDefinition {
  const { id, name, class: heroClass, stats, faithAnchor, passives } = entry;
  return { id, name, class: heroClass, stats, faithAnchor, passives };
}

/** All playable heroes, in heroes.json order. */
export const HEROES: readonly HeroDefinition[] = HEROES_MANIFEST.heroes.map(toHeroDefinition);

export function getHero(id: HeroId): HeroDefinition {
  const hero = HEROES.find((h) => h.id === id);
  if (!hero) throw new Error(`Unknown hero "${id}"`);
  return hero;
}
