# Product

<!-- impeccable:product-schema 1 -->

## Platform

adaptive

## Users
Children aged 5 to 10, mostly in Vietnam, who usually cannot read music. They play on a phone or tablet, either at home with a parent or in a primary-school music class with one school tablet per child, each child choosing any instrument freely. Parents and primary music teachers introduce the app and pass on instructions; they also control tempo, key, scale, reverb, master volume and the Max connection through Adult Mode.

## Product Purpose
Give children a first, playful, hands-on contact with six traditional Vietnamese instruments (đàn bầu, đàn tranh, sáo trúc, đàn t'rưng, trống cơm, cồng chiêng) so they learn how each one sounds and is played, and through that, the culture. Built for the user's brother's university module project (proposal: "original direction" in memory). Success: a child picks it up without instructions, plays something that sounds good, and when they later see the real instrument, already knows how it is played.

## Positioning
Each gesture copies the real playing technique (bầu: pluck the string and bend with the rod; tranh: pluck or sweep a glissando; t'rưng: strike graduated bamboo tubes; trống cơm: centre deep, edge bright; cồng chiêng: strike, hold to ring, touch to stop), on realistic images of the real instruments, with every note locked to a Vietnamese scale (Bắc, Nam, Tây Nguyên) so it always sounds right. Six chibi child players, each holding their instrument, form a virtual band in the spirit of Incredibox, My Singing Monsters and Blob Opera.

## Operating Context
Classroom (several children at once, each on their own tablet) and home (child with a parent). Phones and tablets are designed equally. Sound comes from sfizz on the device; when a laptop runs the original Max 9 patch, the app can drive Max over OSC instead. Show-ready version due within 1 to 2 weeks of 2026-12-18.

## Capabilities and Constraints
- Screens: Stage (the band: drag players onto the stage to join; each plays a preset loop or the child's own 2-bar recording, same tempo and key), six instrument play screens, instrument cards (photo, short fact, short sound clip), Adult Mode (3-second hold, then PIN).
- Interface in Vietnamese (default) and English with a switch; instrument names always stay Vietnamese.
- A "free scale" switch on each instrument screen that children can flip.
- First-time gesture hints, shown once per instrument. Guided play-along with traditional folk tunes is a later extra (the brother checks the notes).
- Max 9 sound code must not be changed. Flutter for Android and iOS (macOS for development only).
- Undecided: whether the band button plays only the players on stage; exact meaning of free scale; play-along scope.

## Brand Commitments
- Name: Melobi.
- Mascot: a warm hoa mai yellow 3D music-note character (`art/accepted/final_mascot_mai_v1.png`), used for the icon, splash and hints.
- Players: six chibi children in matching soft matte 3D, each in regional dress (yellow áo dài, blue áo dài with khăn đóng, áo bà ba with nón lá, áo tứ thân, Ê Đê and Ba Na black with red stripe bands).
- Instruments are realistic, photo-like.
- The user asked for warm, welcoming colour rather than cold tones.

## Evidence on Hand
- Art: `art/accepted/` (players with two playing poses each, realistic instruments, mascot); `art/README.md`, `art/ART-DIRECTION.md` (a proposal, not approved).
- Playing reference: `art/REFERENCE.md` and frame sheets in `art/reference/` (local only).
- Sounds: `Melobi/samples/`, mapped by `Melobi/*.sfz`; band patterns in `Melobi/*.loops.txt`.
- No testimonials, user research or classroom results exist yet; do not invent any.

## Product Principles
1. Low floor, wide walls: a five-year-old can play at once; there is always more to find.
2. The gesture is the lesson: interaction copies the real technique on the real-looking instrument, not buttons and sliders.
3. Nothing sounds wrong: notes lock to Vietnamese scales unless a child chooses free play.
4. Respect the culture: instruments, dress and names are accurate and checked by someone who knows them.
5. No reading required: pictures, motion and sound carry meaning; text is short and secondary.

## Accessibility & Inclusion
Children 5 to 10: large touch targets, no reliance on reading, no time pressure, reduced-motion support, works in a noisy classroom, Vietnamese first.
