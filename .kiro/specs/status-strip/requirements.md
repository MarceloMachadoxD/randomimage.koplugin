# Requirements Document

## Introduction

RandomImage replaces the Kindle sleep screen with a random image from a folder. This feature adds a Status_Strip drawn over that image. The strip always shows the battery level. When the user turns it on, the strip also shows the status of the pet from the sibling plugin MyFriend.PET: the four needs as small bars, a small drawing of the monster and a marker when the pet needs care.

The pet data comes from the public contract that MyFriend.PET publishes in KOReader's `pluginshare` table (`pluginshare.myfriendpet`, contract version 1, read through `getStatus()`). That contract is read-only. RandomImage does not depend on MyFriend.PET being installed or being the selected wallpaper. When anything about the pet fails, RandomImage logs the problem and shows only the battery.

Assumptions made where the request left details open (can be changed during review):
- The strip spans the full screen width, so "position" means top or bottom edge. Left, center and right do not apply.
- The strip height is set as a percent of the screen height. The default of 9% gives 72 px on the 600x800 screen of the Kindle 10th generation. The screen size is the one in use when the image is drawn, so landscape works too.
- With only the battery, the strip is half as tall, but never shorter than one line of text plus padding and border. Otherwise a low percent would leave the text unreadable.
- The Pet_Cell needs two lines of text. When the Strip_Height is too small for that, the strip shows only the battery and logs the reason.
- The strip is rebuilt every time an image is drawn. The battery level on screen is therefore the level at the last wake-up, not a live value. An optional Strip_Time shows the clock time of that reading.
- The strip option is on by default (the battery is always useful). The pet option and the Strip_Time are off by default.
- Bars keep a fixed order: fullness, happiness, energy, hygiene. Per-need highlight is not used. The contract exposes one boolean `needs_care`, and the strip shows a single Care_Marker when it is true.
- A pet that has departed (Care Mode) is treated as no pet: only the battery is shown.
- The mood phrase and the evolution forecast of the contract are not shown in this first version.

## Glossary

- **RandomImage**: The KOReader plugin that changes the sleep screen to a random image from a folder.
- **MyFriend.PET**: The sibling KOReader plugin that keeps a virtual pet. RandomImage reads it and never changes it.
- **Device**: The Kindle (primary target Kindle 10th generation) running KOReader.
- **Sleep_Screen**: The image displayed on the Device while it is suspended.
- **Wallpaper_Option**: The KOReader setting `screensaver_type` with the value `randomimage`, which makes RandomImage draw the Sleep_Screen.
- **Status_Strip**: The band drawn over the Sleep_Screen image that holds the Battery_Cell and, optionally, the Pet_Cell.
- **Strip_Option**: The user setting that turns the Status_Strip on or off. Default on.
- **Pet_Option**: The user setting that turns the Pet_Cell on or off. Default off.
- **Strip_Time_Option**: The user setting that adds the clock time of the battery reading to the Battery_Cell. Default off.
- **Strip_Position**: The user setting `top` or `bottom` for the edge where the Status_Strip sits. Default `bottom`.
- **Strip_Height**: The user setting for the height of the Status_Strip with a Pet_Cell, as a whole percent of the screen height from 5 to 15. Default 9.
- **Text_Height**: The height in pixels of one line of text in the strip font, measured on the Device.
- **Battery_Cell**: The part of the Status_Strip that shows the battery symbol and the level in percent (and the time, when the Strip_Time_Option is on).
- **Pet_Cell**: The part of the Status_Strip that shows the Pet_Sprite or Pose_Symbol, the four Need_Bars and, when needed, the Care_Marker.
- **Need_Bar**: A label and a horizontal bar whose filled part shows one pet need from 0 to 100.
- **Pet_Sprite**: The monster drawing taken from the `sprite` field of the Pet_Status, drawn as filled rectangles in gray tones.
- **Pose_Symbol**: A short text that stands for the pet pose: `z` for sleeping, `:(` for sad, `:)` for happy and `:|` for normal.
- **Care_Marker**: The text `!` drawn next to the Pet_Sprite or Pose_Symbol when the Pet_Status field `needs_care` is true.
- **Pet_Share**: The table `pluginshare.myfriendpet` published by MyFriend.PET. It holds `version` and `getStatus`.
- **Pet_Status**: The table returned by `getStatus()`. RandomImage uses `version`, `needs`, `pose`, `sleeping`, `needs_care`, `departed` and `sprite`.
- **Settings_Menu**: The RandomImage entry in the KOReader Tools menu.
- **Plugin_Text**: Every user-visible string of RandomImage, including menu entries and Need_Bar labels.
- **Documentation**: The README files, the steering files and the manual test list of the RandomImage repository.

## Requirements

### Requirement 1: Battery level on the Sleep_Screen

**User Story:** As a Kindle user, I want to see the battery level on the sleep screen, so that I know how much charge is left without waking the device.

#### Acceptance Criteria

1. WHERE the Strip_Option is on, WHEN RandomImage draws an image on the Sleep_Screen, THE RandomImage SHALL draw the Status_Strip over the image.
2. THE RandomImage SHALL draw the Status_Strip without changing the size or the position of the image beneath it.
3. WHILE the Device reports a battery, THE Status_Strip SHALL show the Battery_Cell with the Device battery symbol and the battery level as a whole percent.
4. WHILE the Device is charging, THE Battery_Cell SHALL use the symbol that the Device power manager gives for the charging state.
5. IF the Device reports no battery, THEN THE Status_Strip SHALL omit the Battery_Cell.
6. WHEN RandomImage replaces the image of a Sleep_Screen that is already on screen, THE RandomImage SHALL rebuild the Status_Strip using the battery level read at that moment.
7. WHILE the Wallpaper_Option is not selected, THE RandomImage SHALL NOT draw a Status_Strip.
8. IF the Status_Strip would hold neither a Battery_Cell nor a Pet_Cell, THEN THE RandomImage SHALL NOT draw the Status_Strip.
9. WHERE the Strip_Time_Option is on, THE Battery_Cell SHALL also show the clock time of the battery reading as hours and minutes.

### Requirement 2: Strip placement and size

**User Story:** As a Kindle user, I want to choose where the strip sits and how tall it is, so that it hides as little of my image as possible.

#### Acceptance Criteria

1. THE Status_Strip SHALL span the full width of the screen.
2. WHERE the Strip_Position is `top`, THE Status_Strip SHALL sit against the top edge of the screen.
3. WHERE the Strip_Position is `bottom`, THE Status_Strip SHALL sit against the bottom edge of the screen.
4. WHILE the Pet_Cell is shown, THE Status_Strip SHALL have a height equal to the Strip_Height percent of the screen height, rounded down to whole pixels.
5. WHILE the Pet_Cell is not shown, THE Status_Strip SHALL have a height equal to the larger of half of the height defined by the Strip_Height, rounded down to whole pixels, and the Text_Height plus 4 pixels of padding above and below plus the 2 pixel border.
6. THE Status_Strip SHALL have a solid white background and a black border line on the edge that faces the image.
7. THE RandomImage SHALL use the screen width and height in effect when the image is drawn, in any orientation.
8. IF the height defined by the Strip_Height is less than two times the Text_Height plus 3 times the 4 pixel padding plus the 2 pixel border, THEN THE RandomImage SHALL NOT show the Pet_Cell, log the cause and show only the Battery_Cell.

### Requirement 3: Strip settings and menu

**User Story:** As a Kindle user, I want to change the strip options from the Tools menu, so that I can adjust it without editing files.

#### Acceptance Criteria

1. THE RandomImage SHALL persist the Strip_Option, with the default on.
2. THE RandomImage SHALL persist the Pet_Option, with the default off.
3. THE RandomImage SHALL persist the Strip_Position, with the default `bottom`.
4. THE RandomImage SHALL persist the Strip_Height as a whole percent from 5 to 15, with the default 9.
5. IF a stored strip setting is missing or has an invalid type or value, THEN THE RandomImage SHALL use the default of that setting.
6. IF the user enters a Strip_Height that is not a whole number from 5 to 15, THEN THE RandomImage SHALL reject the value and keep the previous one.
7. THE Settings_Menu SHALL provide controls for the Strip_Option, the Pet_Option, the Strip_Time_Option, the Strip_Position and the Strip_Height.
8. WHEN the user changes a strip setting, THE RandomImage SHALL apply it the next time an image is drawn.
9. WHERE the Strip_Option is off, THE RandomImage SHALL NOT draw the Status_Strip and SHALL NOT read the Pet_Share.
10. THE RandomImage SHALL persist the Strip_Time_Option, with the default off.

### Requirement 4: Pet needs as bars

**User Story:** As a Kindle user with a MyFriend.PET pet, I want to see its four needs on the sleep screen, so that I know when it needs care.

#### Acceptance Criteria

1. WHERE the Pet_Option is on, WHEN a valid Pet_Status is available, THE Status_Strip SHALL show the Pet_Cell with four Need_Bars in a grid of two rows and two columns.
2. THE Pet_Cell SHALL place the Need_Bars in this order: fullness and happiness in the first row, energy and hygiene in the second row.
3. THE Need_Bar SHALL show a label and a bar whose filled width is the need value divided by 100 of the bar width, rounded down to whole pixels.
4. WHEN a need value is 0, THE Need_Bar SHALL show an empty bar.
5. WHEN a need value is 100, THE Need_Bar SHALL show a completely filled bar.
6. THE Need_Bar labels SHALL be the Plugin_Text strings "Food", "Mood", "Energy" and "Bath" for fullness, happiness, energy and hygiene.
7. WHILE the Pet_Status reports that the pet is sleeping, THE Pet_Cell SHALL show the Need_Bars with the values received.
8. THE Pet_Cell SHALL give every label of the Need_Bars the same column width, equal to the widest of the four labels in the language in use, and SHALL give every bar the same width.
9. IF the bar width would be less than 20 pixels, THEN THE RandomImage SHALL NOT show the Pet_Cell, log the cause and show only the Battery_Cell.
10. WHEN the Pet_Status field `needs_care` is true, THE Pet_Cell SHALL show the Care_Marker next to the Pet_Sprite or the Pose_Symbol.

### Requirement 5: Pet drawing

**User Story:** As a Kindle user, I want to see my pet next to the bars, so that the strip feels like my pet and not only numbers.

#### Acceptance Criteria

1. WHERE the Pet_Option is on, WHEN the Pet_Status holds a valid sprite that fits the strip, THE Pet_Cell SHALL draw the Pet_Sprite at the left edge of the Status_Strip, centered vertically.
2. THE RandomImage SHALL draw the Pet_Sprite at an integer scale equal to the largest whole number such that the scaled height is at most the Status_Strip height minus 4 pixels of padding above and below, and the scaled width is at most 25 percent of the screen width.
3. THE RandomImage SHALL paint each block of the Pet_Sprite as a filled rectangle in the gray tone from the block color, where 0 is black and 255 is white.
4. IF no whole scale of 1 or more satisfies the limits of criterion 2, THEN THE Pet_Cell SHALL show the Pose_Symbol in place of the Pet_Sprite.
5. IF the Pet_Status has no sprite, THEN THE Pet_Cell SHALL show the Pose_Symbol in place of the Pet_Sprite.
6. IF the pose of the Pet_Status is not one of `sleeping`, `sad`, `happy` or `normal`, THEN THE Pet_Cell SHALL use the Pose_Symbol of `normal`.
7. WHERE the sprite holds an icon and the Pet_Sprite is drawn, THE Pet_Cell SHALL draw the icon inside the rectangle of the Pet_Sprite, with its top edge and its right edge on the top edge and the right edge of that rectangle, at the same scale.
8. IF the icon is wider or taller than the sprite, THEN THE RandomImage SHALL draw the Pet_Sprite without the icon.

### Requirement 6: Safe reading of the pet status

**User Story:** As a Kindle user, I want the sleep screen to keep working when the pet data is missing or wrong, so that a pet problem never costs me the image or the battery.

#### Acceptance Criteria

1. WHERE the Pet_Option is off, THE RandomImage SHALL NOT read the Pet_Share.
2. WHERE the Pet_Option is on, WHEN RandomImage builds a Status_Strip, THE RandomImage SHALL call `getStatus` of the Pet_Share once.
3. IF the Pet_Share is missing, or its `getStatus` is not a function, or `getStatus` returns nothing, THEN THE RandomImage SHALL log the cause and show only the Battery_Cell.
4. IF the `version` of the Pet_Share or the `version` of the Pet_Status is not 1, THEN THE RandomImage SHALL log the cause and show only the Battery_Cell.
5. IF `getStatus` raises an error, THEN THE RandomImage SHALL log the error and show only the Battery_Cell.
6. IF a need of the Pet_Status is missing or is not a whole number from 0 to 100, THEN THE RandomImage SHALL log the cause and show only the Battery_Cell.
7. IF the sprite of the Pet_Status is malformed, THEN THE RandomImage SHALL log the cause and draw the Pet_Cell with the Pose_Symbol in place of the Pet_Sprite.
8. THE RandomImage SHALL NOT modify the Pet_Status or call any member of the Pet_Share other than `getStatus`.
9. THE RandomImage SHALL ignore the fields of the Pet_Status that it does not use.
10. IF building the Status_Strip raises an error, THEN THE RandomImage SHALL log the error and draw the image without the Status_Strip.
11. THE RandomImage SHALL NOT enable Wi-Fi or any network connection while building the Status_Strip.
12. IF the Pet_Status field `departed` is true, THEN THE RandomImage SHALL log the cause and show only the Battery_Cell.
13. THE RandomImage SHALL start every log line of the Status_Strip with the text `RandomImage: strip:`.
14. IF the Pet_Status field `needs_care` is not a boolean, THEN THE RandomImage SHALL treat it as false.

### Requirement 7: Language

**User Story:** As a Brazilian Portuguese user, I want the new menu entries and labels in my language, so that the plugin stays consistent.

#### Acceptance Criteria

1. THE RandomImage SHALL provide English and Brazilian Portuguese text for every new Plugin_Text string.
2. IF a translation is missing for the KOReader language, THEN THE RandomImage SHALL show the English string.

### Requirement 8: Documentation

**User Story:** As a developer or user, I want the feature documented, so that I know how to turn it on and what it expects from MyFriend.PET.

#### Acceptance Criteria

1. THE Documentation SHALL describe the strip options and the Pet_Share contract version 1 in the English and Brazilian Portuguese README files.
2. THE Documentation SHALL list every new module in the structure steering file.
3. THE Documentation SHALL list the manual Kindle checks of the strip in `docs/manual-tests.md`.
