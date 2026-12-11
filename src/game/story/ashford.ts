import type { TalkLine } from '../exploration/actors';
import type { StoryLocation } from './story';

const say = (name: string, title: string | null, text: string): TalkLine => ({ name, title, portrait: null, text });

/** Base for Ashford's places: no cutscene, nobody leaves with the hero. */
const PLACE = {
  cutscene: null,
  doneFlag: null,
  departExit: null,
  departedFlag: null,
  talkingProps: null,
} as const;

/**
 * Ashford at night: the town map (its woods, water and graveyard roll for
 * random fights; the lamplit streets are safe) and every building on it that
 * can be entered. Their people are props named `npc_<who>`.
 */
export const ASHFORD_LOCATIONS: readonly StoryLocation[] = [
  {
    ...PLACE,
    id: 'ashford_town',
    name: 'Ashford',
    scene: 'scenes/ashford_town/scene.json',
    // Out by the east road the company is on its way to Morlaine House.
    departExit: 'road_east',
    departedFlag: 'party_left_ashford',
  },
  {
    ...PLACE,
    id: 'ashford_town_hall',
    name: 'Ashford Town Hall',
    scene: 'scenes/ashford_town_hall/scene.json',
    people: {
      npc_reeve: say(
        'Harlan Voss',
        'Reeve of Ashford',
        'Six graves opened in a month, and the dead walking the lanes after dark. Keep to the lamplit streets, Sir Aldric. Out past the lamps, the woods and the water have teeth.',
      ),
      npc_clerk: say('Edwy', 'Town clerk', "I've written the names of the missing in the ledger. I've had to rule a second page."),
    },
  },
  {
    ...PLACE,
    id: 'ashford_cobb_house',
    name: 'The Cobb House',
    scene: 'scenes/ashford_cobb_house/scene.json',
    people: {
      npc_goodwife: say(
        'Mother Cobb',
        null,
        'My Jory went down to the Black Mere for eels three nights back. He came home wet through and stood at the window all night. In the morning he was gone, and the floor was full of water.',
      ),
      npc_pip: say('Pip Cobb', null, "Da's out by the water. Mam says not to go and look for him."),
    },
  },
  {
    ...PLACE,
    id: 'ashford_hollin_house',
    name: 'The Hollin House',
    scene: 'scenes/ashford_hollin_house/scene.json',
    people: {
      npc_hollin: say(
        'Oswin Hollin',
        'Carter',
        'We leave at first light, the whole family. I nailed the windows shut. Something scratched at them till dawn, and the scratches go higher than a man can reach.',
      ),
    },
  },
  {
    ...PLACE,
    id: 'ashford_merchant',
    name: "Tamsin's Goods",
    scene: 'scenes/ashford_merchant/scene.json',
    people: {
      npc_tamsin: say(
        'Tamsin',
        'Shopkeeper',
        "Holy water's sold out, salt too. The bones from the graveyard don't feel arrows much. Hit them with something heavy, or something holy.",
      ),
    },
  },
  {
    ...PLACE,
    id: 'ashford_inn',
    name: 'The Lantern Inn',
    scene: 'scenes/ashford_inn/scene.json',
    people: {
      npc_bram: say('Bram', 'Innkeeper', 'A bed and a hot meal for the Order, no charge. Go on up the stairs whenever you need the rest.'),
      npc_fen: say('Fen', 'Drover', 'Went out by the creek for my dog. Came back without him. There were faces in the water. Faces, I tell you.'),
      npc_ysolde: say('Ysolde', null, "He's had four ales. But he's not lying."),
      npc_stranger: say('Hooded stranger', null, '…'),
    },
    rest: { stairs: 'Rest' },
  },
  {
    ...PLACE,
    id: 'ashford_hut',
    name: "Old Mag's Hut",
    scene: 'scenes/ashford_hut/scene.json',
    people: {
      npc_mag: say(
        'Old Mag',
        'Herb-wife',
        "The bones walk because the ground won't hold them. The ghosts walk because they've nowhere else to go. Steel only tickles a ghost. Prayer and holy fire, that's what they fear. Your priest knows.",
      ),
    },
  },
  {
    ...PLACE,
    id: 'ashford_chapel',
    name: 'Ashford Chapel',
    scene: 'scenes/ashford_chapel/scene.json',
    people: {
      npc_hobb: say(
        'Hobb',
        'Sexton',
        'I dug most of those graves myself. Now I fill them in again every morning. Kneel at the altar if you are hurt. Father Malachai blessed it before he went.',
      ),
    },
    rest: { altar: 'Pray' },
  },
];

/** A lost fight ends here: the company wakes before the altar. */
export const DEFEAT_LOCATION = 'ashford_chapel';
export const DEFEAT_HOTSPOT = 'altar';
export const DEFEAT_TEXT = 'You wake on the chapel floor, the company around you. Hobb found you at the gate and dragged you in. The altar has done the rest.';
export const REST_TEXT: Readonly<Record<string, string>> = {
  Rest: 'The company sleeps a few hours in a warm bed. Everyone is back to full strength.',
  Pray: 'The company kneels. The candle flames stand still, and the wounds close.',
};
