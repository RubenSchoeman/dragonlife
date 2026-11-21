# Farms

[← Wiki home](README.md)

Every [castle](castles.md) has **farms** round it: a stone castle two or three, a fort one or two, fewer where the ground is too steep or wet. A farm stands **150–350 m** from its castle, close enough that the castle's people can come and fight for it, with its gate facing the castle. Like castles, farms come from the **seed**: the same seed always has the same farms, and every player sees them.

## What a farm looks like

- A **yard** of packed earth on a **terrace**: a dry-stone wall as high as the hill falls away under it (up to about 6 m on its low side), with a **ramp** down from the gate.
- A **fence** round the yard, open at the gate.
- The **farmhouse** (white plaster, timber corners) and the **barn** (wood), in the back corners, under gabled roofs. The barn will be the farm's store.
- **Pens** for the animals, each fenced with one gate towards the middle of the yard.
- A stone **well** with a little roof.
- **Fields** round the yard on the open ground: square plots of ploughed, furrowed earth that follow the hill. None lie in front of the gate, where the way to the castle runs.

No trees or bushes grow on a farm's yard, ramp or fields. You can land in the yard, on the roofs and on the fields. Farms can be seen from about 1.2 km away (further with a higher view distance).

## Styles

<!-- table:farms -->
| Style | Built in (most first) | Yard | Animals | Fields | Crops (most first) | Farmers |
|---|---|---|---|---|---|---|
| **Dairy** | Forest, Coast, Plains | 32 m | 6 cows, 6 sheep, 5 goats | 4 plots of 8 m | barley, turnip | 3 |
| **Farm** | Plains, Coast, Forest | 32 m | 10 chickens, 4 pigs, 3 cows | 10 plots of 8 m | wheat, cabbage, carrot, turnip | 3 |
| **Grain farm** | Plains, Coast, Forest | 32 m | 14 chickens, 3 pigs | 18 plots of 8 m | wheat, barley | 4 |
<!-- /table -->

The animals are in the pens; the crops come in a later update (the fields are bare for now).

## Farm animals

Each pen holds one kind: **cows**, **pigs**, **sheep**, **goats** or **chickens** (see the table above, and [Food and hunting](food-and-hunting.md) for each animal's weight, meat and XP). They live only on farms; you never meet them in the wild unless one gets out.

- They **graze** in their pen and wander about it. Come near and they crowd to the **far side of the pen**, facing away; when one takes fright the whole pen does. **Chickens scatter** about the coop instead.
- They cannot climb the fences. You can reach over a fence and **grab** one: farm animals are slow and easy prey. Any adult dragon can **carry off a cow** (up to 120 kg); a cow is beef, a pig pork, a sheep mutton, a chicken a mouthful.
- An animal **dropped outside its pen**, washed out by a water jet, or let out through a **broken fence** is lost to the farm for good and runs free as a wild animal.
- The farm **remembers**: the animals you kill or carry off stay gone when you leave and come back, and after saving and loading. (A farm does not breed new animals yet.)
- **Produce:** cows and goats give milk (a milking every 12 and 24 in-game hours), sheep wool (every 4 days), hens lay eggs (one a day, up to two each in the coop). It waits for the farmers, who come in a later update; `farm produce` shows what is ready.

## Roads

A road runs from each castle's gate to each of its farms, and between neighbouring castles (up to 4 km apart, when no other castle stands between them). Castle roads are wide gravel ways, farm roads narrower earth tracks. Roads go round steep slopes, lakes, castles and fields; no road crosses the sea (there are no bridges). No plants grow on a road. Dig a hole in one and the road is gone there. Roads are drawn within about 800 m (more with a longer view distance). A road may ford a shallow stream (under half a metre deep).

People keep to the roads: a soldier or farmer sent along one walks (or runs) its whole length and goes a fifth faster on it than across open country. Nobody travels the roads on their own yet; that comes with the farmers and the castle coming to a farm's help.

## Coming next

Farms are the start of the **human economy**: people travelling the roads, farmers who plough, sow, water and harvest, and a store in each barn. A dragon will be able to eat the crops, break into the barn and eat what is stored, and burn, freeze or wash the buildings down. Attack a farm and its castle sends soldiers down the road to fight for it.

## Console

| Command | What it does |
|---|---|
| `farms [radius]` | The farms near you, nearest first (6 km by default) |
| `tpfarm [id\|nearest] [yard\|barn\|house\|field\|gate\|above]` | Go to a farm: its yard (the default), the barn's or house's roof, a field, the foot of the gate ramp, or 40 m above it |
| `farm info [id]` | One farm's style, castle, buildings, pens and fields |
| `farm animals [id]` | Each pen: its kind, heads left of full, how many are about |
| `farm produce [id]`, `farm take <pen> [n] [id]` | The milk, eggs and wool ready in each pen; (host) take some |
| `farm fence break <pen> [id]` | (Host) break a pen's gate: its animals run off wild (the gate still looks whole) |
| `roads [radius]` | The roads near you, nearest first (3 km by default): kind, length, or "no way" for a road that would cross the sea |
| `tproad [id\|nearest] [a\|b\|middle\|<0..1>]` | Go onto a road: its middle (the default), either end, or a share of its length |
| `road info [id]` | One road's length, width, ends, steepest slope and lowest point |
| `road walk <role> [run] [id]` | (Host) put a human at the road's end nearer you, walking (or running) it to the other end |
