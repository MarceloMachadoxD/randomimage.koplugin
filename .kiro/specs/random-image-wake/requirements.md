# Requirements Document

## Introduction

RandomImage is a KOReader plugin for Kindle (primary target: Kindle 10th generation, 2019, 6" screen). While the device is asleep, the plugin periodically wakes it using the real-time clock (RTC), replaces the sleep screen with a new randomly chosen image from a user-configured folder, and puts the device back to sleep. No network connection is used. The wake and sleep cycle follows the "Active Sleep" approach of the WeatherLockscreen plugin, without any weather data.

Assumptions made where the request left details open (can be changed during review):
- The image choice is random but never repeats the image shown immediately before, when more than one image is available.
- Subfolders are searched only when the user enables that option.
- The interval is chosen from presets in hours (12 and 24 hours recommended for battery life). A custom value in minutes is also allowed, with a minimum of 5 minutes, because the Kindle drops wake-up alarms shorter than about 2 minutes.

## Glossary

- **RandomImage**: The KOReader plugin specified by this document.
- **KOReader**: The open-source document reader application that hosts the plugin.
- **Device**: The Kindle (primary target Kindle 10th generation) running KOReader.
- **Image_Folder**: The folder chosen by the user that contains the candidate images.
- **Supported_Image**: A file in the Image_Folder whose extension is one of png, jpg, jpeg, bmp, gif, or webp, compared case-insensitively.
- **Sleep_Screen**: The image displayed on the Device while it is suspended.
- **Refresh_Interval**: The number of minutes between scheduled wake-ups, set by the user.
- **Interval_Preset**: A ready-made Refresh_Interval choice expressed in hours.
- **Wake_Cycle**: One sequence of RTC wake-up, Sleep_Screen replacement, and return to suspend.
- **RTC_Alarm**: A wake-up alarm registered with the Device real-time clock through the KOReader wakeup manager.
- **Battery_Threshold**: The battery percentage below which scheduled Wake_Cycles stop, set by the user.
- **Settings_Menu**: The RandomImage entry in the KOReader Tools menu.
- **Last_Image**: The Supported_Image shown on the Sleep_Screen in the most recent Wake_Cycle or manual refresh.
- **Wallpaper_Menu**: The KOReader menu at Settings > Screen > Sleep screen > Wallpaper, where the user chooses what the Sleep_Screen shows.
- **Plugin_Text**: Every user-visible string of the RandomImage, including menu entries, toggles, prompts, and messages.
- **KOReader_Language**: The interface language selected by the user in KOReader.
- **Translation_File**: A gettext .po file in the RandomImage that maps English Plugin_Text to a translated string for one language.
- **RandomImage_Wallpaper_Option**: The RandomImage entry in the Wallpaper_Menu, stored as the KOReader setting screensaver_type with the value randomimage.

## Requirements

### Requirement 1: Configure the image folder

**User Story:** As a Kindle user, I want to choose a folder of my own images, so that the Sleep_Screen only shows pictures I selected.

#### Acceptance Criteria

1. THE RandomImage SHALL provide a Settings_Menu entry for selecting the Image_Folder.
2. WHEN the user selects a folder in the Settings_Menu, THE RandomImage SHALL persist the folder path in its settings.
3. WHEN KOReader restarts, THE RandomImage SHALL restore the previously saved Image_Folder.
4. WHERE the include-subfolders option is enabled, THE RandomImage SHALL treat Supported_Images in subfolders of the Image_Folder as candidates.
5. IF no Image_Folder is configured, THEN THE RandomImage SHALL NOT register an RTC_Alarm.

### Requirement 2: Configure the refresh interval

**User Story:** As a Kindle user, I want to set how often the image changes, so that I can balance freshness and battery life.

#### Acceptance Criteria

1. THE RandomImage SHALL provide a Settings_Menu entry for setting the Refresh_Interval.
2. THE RandomImage SHALL offer the Interval_Presets of 1, 3, 6, 12, and 24 hours in the Settings_Menu entry for the Refresh_Interval.
3. THE RandomImage SHALL mark the 12-hour and 24-hour Interval_Presets in the Settings_Menu as recommended to save battery.
4. WHEN the Refresh_Interval entry is opened for the first time, THE RandomImage SHALL preselect the 12-hour Interval_Preset.
5. WHERE the user chooses a custom Refresh_Interval, THE RandomImage SHALL accept a value in minutes.
6. WHEN the user enters a custom Refresh_Interval below 60 minutes, THE RandomImage SHALL show a message that short intervals drain the battery faster and SHALL accept the value.
7. IF the user enters a Refresh_Interval lower than 5 minutes, THEN THE RandomImage SHALL reject the value and keep the previous Refresh_Interval.
8. WHEN the user saves a valid Refresh_Interval, THE RandomImage SHALL persist the value in its settings.
9. WHEN the user saves a valid Refresh_Interval while scheduling is enabled, THE RandomImage SHALL replace the pending RTC_Alarm with one set to the new Refresh_Interval from the current time.

### Requirement 3: Enable and disable scheduling

**User Story:** As a Kindle user, I want to turn the automatic image change on and off, so that I can return to normal sleep behavior.

#### Acceptance Criteria

1. THE RandomImage SHALL provide a Settings_Menu toggle that enables or disables scheduled Wake_Cycles.
2. WHEN the user enables scheduling and an Image_Folder is configured, THE RandomImage SHALL register an RTC_Alarm set to the Refresh_Interval from the current time.
3. WHEN the user disables scheduling, THE RandomImage SHALL remove the pending RTC_Alarm.
4. WHEN KOReader restarts with scheduling enabled, THE RandomImage SHALL restore the enabled state from its settings.

### Requirement 4: Wake the Device on schedule

**User Story:** As a Kindle user, I want the Kindle to wake itself while locked, so that the image changes without my interaction.

#### Acceptance Criteria

1. WHILE the Device is suspended and scheduling is enabled, THE RandomImage SHALL keep an RTC_Alarm registered for the next Wake_Cycle.
2. WHEN the RTC_Alarm fires, THE RandomImage SHALL start a Wake_Cycle.
3. WHEN a Wake_Cycle starts, THE RandomImage SHALL NOT require or enable a network connection.
4. WHEN a Wake_Cycle completes, THE RandomImage SHALL register the next RTC_Alarm set to the Refresh_Interval from the current time.

### Requirement 5: Replace the Sleep_Screen with a random image

**User Story:** As a Kindle user, I want a different random image on each wake-up, so that my lock screen stays varied.

#### Acceptance Criteria

1. WHEN a Wake_Cycle starts, THE RandomImage SHALL select one Supported_Image at random from the candidates in the Image_Folder.
2. WHEN more than one Supported_Image is available, THE RandomImage SHALL select a Supported_Image different from the Last_Image.
3. WHEN a Supported_Image is selected, THE RandomImage SHALL display it as the Sleep_Screen using the KOReader sleep screen image display settings.
4. WHEN a Supported_Image is displayed, THE RandomImage SHALL record it as the Last_Image.
5. IF the Image_Folder contains exactly one Supported_Image, THEN THE RandomImage SHALL display that Supported_Image.
6. IF the Image_Folder contains no Supported_Image, THEN THE RandomImage SHALL leave the Sleep_Screen unchanged and complete the Wake_Cycle.
7. IF the selected Supported_Image cannot be decoded, THEN THE RandomImage SHALL select another candidate and, IF all candidates fail, THEN THE RandomImage SHALL leave the Sleep_Screen unchanged.

### Requirement 6: Return to sleep after each Wake_Cycle

**User Story:** As a Kindle user, I want the Kindle to go back to sleep automatically, so that battery use stays low.

#### Acceptance Criteria

1. WHEN the Sleep_Screen has been refreshed in a Wake_Cycle, THE RandomImage SHALL suspend the Device.
2. IF a Wake_Cycle fails at any step, THEN THE RandomImage SHALL suspend the Device and register the next RTC_Alarm.
3. WHEN the user presses the power button during a Wake_Cycle, THE RandomImage SHALL cancel the automatic suspend and leave the Device awake.
4. WHEN a Wake_Cycle was started by an RTC_Alarm, THE RandomImage SHALL NOT wake the Device display for the user.

### Requirement 7: Protect the battery

**User Story:** As a Kindle user, I want scheduled wake-ups to stop when the battery is low, so that the Kindle does not drain completely.

#### Acceptance Criteria

1. THE RandomImage SHALL provide a Settings_Menu entry for setting the Battery_Threshold as a percentage, with a default of 20.
2. IF the battery level is below the Battery_Threshold when a Wake_Cycle starts, THEN THE RandomImage SHALL skip image replacement, suspend the Device, and NOT register a further RTC_Alarm.
3. WHEN the Device is charging, THE RandomImage SHALL run Wake_Cycles regardless of the battery level.
4. WHEN the battery level is at or above the Battery_Threshold again and the user wakes the Device, THE RandomImage SHALL register the next RTC_Alarm if scheduling is enabled.

### Requirement 8: Manual refresh

**User Story:** As a Kindle user, I want to change the image on demand, so that I can test my setup without waiting for the interval.

#### Acceptance Criteria

1. THE RandomImage SHALL provide a Settings_Menu action that selects and applies a new random Supported_Image immediately.
2. WHEN the user triggers the manual refresh, THE RandomImage SHALL NOT suspend the Device.
3. IF the manual refresh finds no Supported_Image, THEN THE RandomImage SHALL show a message to the user that the Image_Folder has no usable images.

### Requirement 9: Device support and compatibility

**User Story:** As a Kindle 10th generation owner, I want the plugin to work on my device, so that I can use it daily.

#### Acceptance Criteria

1. THE RandomImage SHALL load as a standard KOReader plugin directory named randomimage.koplugin.
2. WHERE the Device is a Kindle 10th generation, THE RandomImage SHALL run Wake_Cycles with RTC wake-up support.
3. IF the Device does not support RTC wake-up, THEN THE RandomImage SHALL show a message in the Settings_Menu that scheduled wake-ups are unavailable and SHALL NOT register an RTC_Alarm.
4. THE RandomImage SHALL NOT overwrite or modify any Supported_Image in the Image_Folder.
5. IF an unexpected error occurs in any RandomImage operation, THEN THE RandomImage SHALL log the error and allow KOReader to continue running.

### Requirement 10: Select RandomImage as the wallpaper

**User Story:** As a Kindle user, I want to pick RandomImage in the Sleep screen Wallpaper menu, so that it works like any other KOReader wallpaper choice.

#### Acceptance Criteria

1. THE RandomImage SHALL add the RandomImage_Wallpaper_Option to the Wallpaper_Menu.
2. WHEN the user selects the RandomImage_Wallpaper_Option, THE RandomImage SHALL set the KOReader setting screensaver_type to randomimage.
3. WHILE the RandomImage_Wallpaper_Option is selected, THE RandomImage SHALL show a checked mark next to it in the Wallpaper_Menu.
4. WHEN the Device suspends while the RandomImage_Wallpaper_Option is selected, THE RandomImage SHALL display a random Supported_Image as the Sleep_Screen.
5. WHEN the user selects a different wallpaper option in the Wallpaper_Menu, THE RandomImage SHALL remove the pending RTC_Alarm and stop Wake_Cycles.
6. WHEN the user selects the RandomImage_Wallpaper_Option while scheduling is enabled, THE RandomImage SHALL register an RTC_Alarm set to the Refresh_Interval from the current time.
7. WHILE the RandomImage_Wallpaper_Option is not selected, THE RandomImage SHALL NOT change the Sleep_Screen.
8. IF the RandomImage_Wallpaper_Option is selected and no Image_Folder is configured, THEN THE RandomImage SHALL show a message asking the user to choose an Image_Folder.

### Requirement 11: Localization in English and Brazilian Portuguese

**User Story:** As a Brazilian Kindle user, I want the plugin menus and messages in Brazilian Portuguese, so that I can use it in my own language, while English remains available.

#### Acceptance Criteria

1. THE RandomImage SHALL define all Plugin_Text in English as the default language.
2. THE RandomImage SHALL include a Translation_File for Brazilian Portuguese (pt_BR).
3. WHERE the KOReader_Language is Brazilian Portuguese, THE RandomImage SHALL display Plugin_Text in Brazilian Portuguese.
4. WHERE the KOReader_Language is English, THE RandomImage SHALL display Plugin_Text in English.
5. IF the KOReader_Language has no Translation_File, THEN THE RandomImage SHALL display Plugin_Text in English.
6. IF a Plugin_Text string has no entry in the Translation_File for the KOReader_Language, THEN THE RandomImage SHALL display that string in English.
7. THE Translation_File for Brazilian Portuguese SHALL contain a translation for every Plugin_Text string, including the RandomImage_Wallpaper_Option label.
