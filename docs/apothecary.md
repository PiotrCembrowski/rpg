# Apothecaries

After defending the chapel, follow the golden mortar on the atlas to Ashford. Press **E** on arrival to walk to Blackthorn. In town you can also select the shop on the local map or enter through the riverside door. The campaign services menu opens the same interior.

| Settlement | Merchant | Supplies |
| --- | --- | --- |
| Ashford | Elias Blackthorn, The Blackthorn Apothecary | Full range. Sacred Elixir unlocks after saving Bellhaven. |
| Bellhaven | Mara Vale, The Silver Rue | Advanced healing, tonics and remedies |
| Hollow End | Orrin Reed, Hollow End Herb House | Basic healing, bandages, antidote and plague remedy |

The atlas uses the Watcher’s Keep and Greenholt markers for Bellhaven and Hollow End. Regional shops unlock with their chapters.

## Controls

- Walk with WASD, arrows or click. Click the physician or press **E** to approach. **Esc** backs out. **R** in Blackthorn opens the herbalist’s back room.
- Use Up and Down to browse, Left and Right for quantity, **M** for maximum, **Tab** to change trade mode and **Enter** to confirm. Hover over a row for its effect.
- Right-click the potion belt to change the selected dose. Click it or press **H** to treat the standing companion with the lowest percentage of HP. The belt waits one second between doses. Use Items to choose the patient yourself.
- In combat **H** opens targeting for an available healing potion from the command menu. Confirming uses the normal item action. Change the shortcut under Project Settings → Input Map → quick_medicine.

## Economy and effects

Prices use campaign silver. Resale defaults to half price rounded down, with a minimum of one silver. Repurchase sold doses from the same merchant for the amount received. Holy water from free church refills cannot be sold.

Minor potions and bandages are unlimited. Other stock replenishes 24, 48 or 72 in-game hours after the first purchase from a batch. Travel and rest advance this clock. Saves retain each merchant’s quantities, deadlines and buyback stock.

Potion of Refreshment restores 2 class resource points in combat. Greater Potion of Refreshment restores 6. Stamina Tonic restores 3. Plague remedy treats poison, shaken and corruption. Vitality raises maximum HP for one battle. Bandages heal over ten seconds outside battle or three turns in combat.

## Tuning

Open godot/shops/town.tres, city.tres or village.tres in the Godot Inspector. Prices define accepted medicines. Stock defines the local catalogue, with -1 for unlimited. Hours sets the refill interval per item and Gates maps items to story flags. Keep resource filenames stable because they identify saved shop records. Item identities and effects live in godot/data/design/items.json and balance.json.

Run sh run_tests.sh from godot after importing the project in Godot 4.8. The merchant and navigation checks live in tests/test_apothecary.gd and tests/test_atlas.gd.
