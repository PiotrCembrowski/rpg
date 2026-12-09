import manorJson from '../../../assets/manor/manor.json';
import { LocationGraph } from './LocationGraph';
import type { ManorData } from './manorTypes';
import { parseManorData } from './parseManor';

/** Folder (inside assets/) that manor.json lives in; its `maps` paths are relative to it. */
export const MANOR_DIR = 'manor';

/** The validated contents of assets/manor/manor.json. */
export const MANOR: ManorData = parseManorData(manorJson, 'assets/manor/manor.json');

export const MANOR_GRAPH = new LocationGraph(MANOR);

/** Where New Game starts: the estate gate. */
export const START_NODE = 'E1';
