import type { TalkLine } from '../exploration/actors';

const say = (name: string, title: string | null, text: string): TalkLine => ({ name, title, portrait: null, text });

/**
 * Story data for Ashford's baked scenes (assets/scenes3d/): who the people
 * standing in each place are and what they say (by the sprite preset the
 * scene's `npcs` use), where the company can rest, and which way out takes
 * the party along to Morlaine House. Lines are placeholders until the town's
 * script is written.
 */
export interface TownPlace {
  /** Baked scene id (assets/scenes3d/<id>/). */
  readonly id: string;
  /** People by sprite preset. */
  readonly people: Readonly<Record<string, TalkLine>>;
  /** Talking to this preset lets the company rest (heals everyone); the label picks the text. */
  readonly rest?: { readonly preset: string; readonly label: 'Rest' | 'Pray' };
  /** Taking this exit sets `departedFlag` (the companions go with the hero). */
  readonly departExit?: string;
  readonly departedFlag?: string;
}

const PLACES: readonly TownPlace[] = [
      {
        id: 'ashford',
        departExit: 'road_east',
        departedFlag: 'party_left_ashford',
        people: {
          watchman: say('Sergeant Brask', 'Town watch', "The bridge is as far as I go after dark. Past the river it's the graveyard, and past that the woods. Neither stays quiet these nights."),
          priest: say('Brother Ansel', 'Chapel of St. Ashford', 'Father Malachai blessed the altar before he rode out. If the dead mark you, come inside and kneel.'),
          oldwoman: say('Old Bet', null, "The market's shut, but I come every night. Somebody has to see who's still standing."),
          boy: say('Pip', null, 'Mam says the lights in the graveyard are marsh-fire. Mam says lots of things.'),
          maid: say('Ysolde', 'The Ashen Cup', "Come in, sir knight, the fire's lit. Nobody wants to drink alone tonight."),
          patron: say('Oswin Hollin', 'Carter', 'We leave at first light, the whole family. Something scratched at the shutters till dawn, and the scratches go higher than a man can reach.'),
          herbalist: say('Old Mag', 'Herb-wife', "Inside if you want words. Out here I'm watching the river."),
          elder: say('Harlan Voss', 'Reeve of Ashford', 'Six graves opened in a month, and the dead walking the lanes after dark. Keep to the lamplit streets, Sir Aldric. Out past the lamps, the woods and the water have teeth.'),
        },
      },
      {
        id: 'tavern',
        rest: { preset: 'barkeep', label: 'Rest' },
        people: {
          barkeep: say('Bram', 'Innkeeper', 'A bed and a hot meal for the Order, no charge. Sleep as long as you need.'),
          patron: say('Fen', 'Drover', 'Went out by the creek for my dog. Came back without him. There were faces in the water. Faces, I tell you.'),
          maid: say('Ysolde', null, "He's had four ales. But he's not lying."),
          hooded: say('Hooded stranger', null, '…'),
          watchman: say('Corwin', 'Town watch, off duty', 'Three of us on the night watch now. There were seven in spring.'),
        },
      },
      {
        id: 'chapel',
        rest: { preset: 'priest', label: 'Pray' },
        people: {
          priest: say('Brother Ansel', 'Chapel of St. Ashford', 'Kneel at the altar if you are hurt. Father Malachai blessed it before he went.'),
          oldwoman: say('Goody Marsh', null, "I light a candle for each of them. I've run out of candles."),
        },
      },
      {
        id: 'council',
        people: {
          elder: say('Harlan Voss', 'Reeve of Ashford', "I've had the clerk write the names of the missing in the ledger. He's had to rule a second page."),
          watchman: say('Captain Rook', 'Captain of the watch', "The Reeve wants the lamps lit till dawn. Oil's running short. So are men."),
        },
      },
      {
        id: 'library',
        people: {
          scholar: say('Master Aubrey', 'Keeper of the books', "Morlaine House? There's a chronicle of the family on the top shelf. Half its pages are cut out, cleanly, with a knife."),
        },
      },
      {
        id: 'cottage',
        people: {
          oldwoman: say('Widow Hale', null, 'My Jory went down to the water for eels three nights back. He came home wet through and stood at the window all night. In the morning he was gone, and the floor was full of water.'),
          boy: say('Pip Hale', null, "Da's out by the water. Mam says not to go and look for him."),
        },
      },
      {
        id: 'storeroom',
        people: {
          watchman: say('Gil', 'Watchman', "Holy water's gone, salt too. The bones from the graveyard don't feel arrows much. Hit them with something heavy, or something holy."),
        },
      },
      {
        id: 'herbalist',
        people: {
          herbalist: say('Old Mag', 'Herb-wife', "The bones walk because the ground won't hold them. The ghosts walk because they've nowhere else to go. Steel only tickles a ghost. Prayer and holy fire, that's what they fear. Your priest knows."),
        },
      },
];

export const ASHFORD_PLACES: ReadonlyMap<string, TownPlace> = new Map(PLACES.map((p) => [p.id, p]));

/** Anyone not written for a place still says something. */
const ANYONE: Readonly<Record<string, TalkLine>> = {
  watchman: say('Watchman', null, 'Keep to the light, sir.'),
  priest: say('Priest', null, 'Go with the Light.'),
  oldwoman: say('Old woman', null, 'Mind the river after dark.'),
  boy: say('Boy', null, 'Are you really a knight?'),
  maid: say('Serving girl', null, 'Busy night. Nobody wants to go home.'),
  patron: say('Townsman', null, "I'm not going out there again."),
  herbalist: say('Herb-wife', null, 'Wormwood for the fever, rue for the fear.'),
  elder: say('Elder', null, 'Ashford has stood two hundred years. It will stand another night.'),
  barkeep: say('Barkeep', null, 'What will it be?'),
  hooded: say('Stranger', null, '…'),
  scholar: say('Scholar', null, 'Quietly, please.'),
};

/** What an NPC of `preset` in place `id` says. */
export function townLine(id: string, preset: string): TalkLine {
  return ASHFORD_PLACES.get(id)?.people[preset] ?? ANYONE[preset] ?? say('Townsfolk', null, '…');
}

/**
 * The old 2D town and its buildings (assets/scenes/ashford_*), now replaced.
 * A save made in one of them resumes in the new scene here: the town at its
 * start spawn, a building at its door.
 */
export const LEGACY_ASHFORD: Readonly<Record<string, string>> = {
  ashford_town: 'ashford',
  ashford_town_hall: 'council',
  ashford_inn: 'tavern',
  ashford_chapel: 'chapel',
  ashford_hut: 'herbalist',
  ashford_merchant: 'storeroom',
  ashford_cobb_house: 'cottage',
  ashford_hollin_house: 'library',
};

/** A lost fight ends here: the company wakes before the altar. */
export const DEFEAT_LOCATION = 'chapel';
export const DEFEAT_SPAWN = 'altar';
export const DEFEAT_TEXT = 'You wake on the chapel floor, the company around you. The sexton found you at the gate and dragged you in. The altar has done the rest.';
export const REST_TEXT: Readonly<Record<string, string>> = {
  Rest: 'The company sleeps a few hours in a warm bed. Everyone is back to full strength.',
  Pray: 'The company kneels. The candle flames stand still, and the wounds close.',
};
