# Requirements Document

## Introduction

The Status_Strip of RandomImage (spec `status-strip`) shows the battery and, with the Pet_Option on, the pet of the sibling plugin MyFriend.PET: a drawing, four Need_Bars and a Care_Marker. This feature adds a short text, the Evolution_Hint, that tells the user the pet is about to change: either to evolve to the next form, or, in the last form of a family, to bring a new monster.

The data is already in the public contract of MyFriend.PET (`pluginshare.myfriendpet.getStatus()`, version 1), in the optional `evolution` field: `ready`, `kind`, `progress`, `remaining` and `unit`. MyFriend.PET needs no change.

The hint is a setting with three values: off, only when ready (default), and with progress. The text sits next to the pet drawing, beside the Care_Marker, so the Need_Bars keep their two columns and only get narrower while a hint is shown.

Assumptions made where the request left details open (can be changed during review):
- The hint is text, not a bar and not an icon. The words are "Evo" and "New" (pt-BR "Evo" and "Novo"). When the change is ready the hint is the word followed by `!`, for example "Evo!", so it reads as something to act on. In the progress mode, before it is ready, the hint is the word followed by the percent, for example "Evo 60%".
- The default is "only when ready", because the user mostly needs to know when to open the pet.
- The remaining pages or days (`remaining` and `unit`) are not shown, because they differ between reading mode and Care Mode.
- The text follows `ready`. The progress can reach 100 percent while `ready` stays false (for example in Care Mode when the family has no form for poor care). In the progress mode the text then reads "Evo 100%".
- The space for the hint is the width of the text actually shown, and it is taken from the bars only while a hint is shown. When there is nothing to show, the bars use the whole width, as in `status-strip`. In the progress mode the width can change by a few pixels between wake-ups, because the percent has one to three digits.
- When the bars do not fit, the hint is the first thing dropped, before the sprite and before the pet.
- The Need_Bars and the Care_Marker of `status-strip` are not changed.

## Glossary

- **RandomImage**: The KOReader plugin that changes the sleep screen to a random image from a folder.
- **MyFriend.PET**: The sibling KOReader plugin that keeps a virtual pet. RandomImage reads it and never changes it.
- **Status_Strip**: The band drawn over the Sleep_Screen image (spec `status-strip`).
- **Pet_Cell**: The part of the Status_Strip that shows the Pet_Sprite or Pose_Symbol, the Need_Bars, the Care_Marker and the Evolution_Hint.
- **Need_Bar**: A label and a horizontal bar whose filled part shows one pet need from 0 to 100.
- **Care_Marker**: The text `!` next to the Pet_Sprite when the pet needs care (spec `status-strip`).
- **Pet_Share**: The table `pluginshare.myfriendpet` published by MyFriend.PET.
- **Pet_Status**: The table returned by `getStatus()` of the Pet_Share.
- **Evolution_Status**: The optional `evolution` field of the Pet_Status. RandomImage uses `ready`, `kind` and `progress`. It is nil when the monster is not loaded or has departed.
- **Evolution_Kind**: The `kind` of the Evolution_Status: `evolve` when the monster has a next form, `new_monster` when it is in the last form of its family.
- **Evolution_Option**: The user setting for the Evolution_Hint, with the values `off`, `ready` and `progress`. Default `ready`.
- **Evolution_Hint**: The text shown next to the Care_Marker. It is the Evolution_Word followed by `!` when the change is ready, or, in the `progress` mode before it is ready, the Evolution_Word, a space and the percent.
- **Evolution_Word**: The Plugin_Text "Evo" for the Evolution_Kind `evolve` and "New" for `new_monster`.
- **Settings_Menu**: The RandomImage entry in the KOReader Tools menu.
- **Plugin_Text**: Every user-visible string of RandomImage.
- **Documentation**: The README files, the steering files and the manual test list of the RandomImage repository.

## Requirements

### Requirement 1: Evolution hint

**User Story:** As a Kindle user with a MyFriend.PET pet, I want a short text on the sleep screen when my pet is ready to change, so that I know when to open the pet and let the change happen.

#### Acceptance Criteria

1. WHERE the Pet_Option is on and the Evolution_Option is `ready`, WHEN a valid Pet_Status holds a valid Evolution_Status with `ready` true, THE Pet_Cell SHALL show the Evolution_Hint as the Evolution_Word followed by `!`, for example "Evo!".
2. WHERE the Evolution_Option is `ready`, WHEN `ready` is false, THE Pet_Cell SHALL NOT show the Evolution_Hint, whatever the `progress`.
3. WHERE the Evolution_Option is `progress`, WHEN a valid Evolution_Status is present and `ready` is false, THE Pet_Cell SHALL show the Evolution_Hint as the Evolution_Word, a space and the `progress` as a whole percent, for example "Evo 60%".
4. WHERE the Evolution_Option is `progress`, WHEN `ready` is true, THE Pet_Cell SHALL show the Evolution_Hint as the Evolution_Word followed by `!`.
5. WHEN the Evolution_Kind is `evolve`, THE Evolution_Word SHALL be the Plugin_Text "Evo". WHEN it is `new_monster`, THE Evolution_Word SHALL be the Plugin_Text "New".
6. WHERE the Evolution_Option is `off`, THE Pet_Cell SHALL NOT show the Evolution_Hint.
7. IF the Pet_Status has no Evolution_Status, THEN THE Pet_Cell SHALL NOT show the Evolution_Hint and SHALL NOT log anything.
8. WHILE the Pet_Status reports that the pet is sleeping, THE Evolution_Hint SHALL follow the same rules as for an awake pet.
9. THE Evolution_Hint SHALL NOT change the height of the Status_Strip.

### Requirement 2: Evolution setting and menu

**User Story:** As a Kindle user, I want to choose how much evolution information the strip shows, so that it fits how I use the pet.

#### Acceptance Criteria

1. THE RandomImage SHALL persist the Evolution_Option with the values `off`, `ready` and `progress`, and the default `ready`.
2. IF the stored Evolution_Option is missing or has a value other than these three, THEN THE RandomImage SHALL use the default.
3. IF a caller sets an Evolution_Option other than these three, THEN THE RandomImage SHALL reject it and keep the previous value.
4. THE Settings_Menu SHALL provide a control for the Evolution_Option with the three values as a radio choice, inside the "Status strip" menu.
5. WHEN the user changes the Evolution_Option, THE RandomImage SHALL apply it the next time an image is drawn.
6. WHERE the Evolution_Option is `off`, THE RandomImage SHALL NOT use the Evolution_Status for drawing and SHALL NOT log anything about it.

### Requirement 3: Hint layout and fallback

**User Story:** As a Kindle user, I want the hint to fit without squeezing the rest of the strip, so that the strip stays readable.

#### Acceptance Criteria

1. THE Pet_Cell SHALL place the Evolution_Hint in the left area, to the right of the Pet_Sprite or Pose_Symbol and, when shown, to the right of the Care_Marker, vertically centered.
2. THE Pet_Cell SHALL reserve for the Evolution_Hint the width of the text shown, measured in the language in use, and only while a hint is shown.
3. WHILE no Evolution_Hint is shown, THE Pet_Cell SHALL use the same layout and bar width as in the spec `status-strip`.
4. THE Pet_Cell SHALL keep the Evolution_Hint inside the Status_Strip, without overlapping the pet drawing, the Care_Marker, the Need_Bars or the Battery_Cell.
5. IF the bar width with the Evolution_Hint would be less than 20 pixels, THEN THE RandomImage SHALL drop the Evolution_Hint, keep the Pet_Sprite and log the cause.
6. IF the bar width is still less than 20 pixels without the Evolution_Hint, THEN THE RandomImage SHALL apply the fallbacks of the `status-strip` spec: the Pose_Symbol in place of the Pet_Sprite, then only the Battery_Cell with the cause logged.
7. WHEN both the Care_Marker and the Evolution_Hint are shown, THE Pet_Cell SHALL leave a gap of at least 8 pixels between them, so that the two do not read as one message.
8. WHEN no Evolution_Hint is shown, THE Pet_Cell SHALL have exactly the same rectangles as it has with the Evolution_Option `off`, whatever the Evolution_Option and the Evolution_Status.

### Requirement 4: Safe reading of the evolution data

**User Story:** As a Kindle user, I want a wrong evolution value to cost only the hint, so that the rest of my pet and the battery still show.

#### Acceptance Criteria

1. WHERE the Evolution_Option is not `off`, IF the Evolution_Status is present but is not a table, or its `kind` is not `evolve` or `new_monster`, or its `ready` is not a boolean, or its `progress` is not a whole number from 0 to 100, THEN THE RandomImage SHALL log the cause and omit the Evolution_Hint only.
2. WHEN the Evolution_Hint is omitted, THE RandomImage SHALL still show the Need_Bars, the Pet_Sprite or Pose_Symbol and the Care_Marker.
3. THE RandomImage SHALL NOT modify the Evolution_Status.
4. THE RandomImage SHALL ignore the fields of the Evolution_Status that it does not use, including `remaining` and `unit`.
5. THE RandomImage SHALL start every log line about the Evolution_Status or the Evolution_Hint with the text `RandomImage: strip:`.

### Requirement 5: Language

**User Story:** As a Brazilian Portuguese user, I want the new texts in my language, so that the strip stays consistent.

#### Acceptance Criteria

1. THE RandomImage SHALL provide English and Brazilian Portuguese text for every new Plugin_Text string: "Evo", "New", and the menu entries "Evolution hint", "Off", "Only when ready" and "With progress".
2. IF a translation is missing for the KOReader language, THEN THE RandomImage SHALL show the English string.

### Requirement 6: Documentation

**User Story:** As a user or developer, I want the hint documented, so that I know what the text and the setting mean.

#### Acceptance Criteria

1. THE Documentation SHALL describe the Evolution_Hint, its three modes, the two words and the fallback in the English and Brazilian Portuguese README files.
2. THE Documentation SHALL list the manual Kindle checks of the Evolution_Hint in `docs/manual-tests.md`.
