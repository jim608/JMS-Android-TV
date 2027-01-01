# JMS 0.12.1-jms.88

## Changed

- The home carousel pauses when it leaves the screen. The player combines consecutive seek commands into a single on-screen indicator.
- Large subtitle files and viewing history now load in the background to reduce interruptions while scrolling.

## Fixed

- Video details keep their dark background during loading, retries and transitions. When a logo is missing, long titles can wrap clear of the controls.
- Fixed the details screen entering picture-in-picture when opening the native player. Tracks selected from an album now play in the order shown.
- Improved text contrast in settings and categories. Time fields can scroll into view while the on-screen keyboard is open.

## Update notes

- The Android TV prerelease uses version code 100099 and supports ARM64 and ARMv7.

# JMS 0.12.1-jms.87

## Added

- Explore daily, weekly and monthly trends in your 2026 recap, including active dates, longest streak and favourite viewing times.
- Select a day or the full week from the date range menu in Following. Filter episodes by availability or resume progress.

## Changed

- Reduced repeated reads on the home screen, in search, in the live TV guide and in offline libraries. Large lists load posters and queue entries on demand.
- Administrators can review folder additions and removals before applying them. JMS checks each change against the server.

## Fixed

- Fixed incorrect selection of repeated songs in playlists and stopped stale responses from updating the screen after account changes.
- Improved remote navigation through the recap and restored focus when returning to lists. Ambient light pauses extra sampling when the picture is hidden.

## Update notes

- Jellyfin viewing hours are estimates based on the last play date, runtime and resume position. Each item counts once. Replays can move an item to another year.
- The Android TV prerelease uses version code 100098 and supports ARM64 and ARMv7.

# JMS 0.12.1-jms.86

## Added

- Viewing stats now read watched and in-progress items from your Jellyfin account. Your 2026 year in review includes monthly hours, active days, top titles and genres. Save a recap card without titles or account details.
- Following now shows a weekly schedule with posters, air times, availability and progress when the server supplies them.

## Changed

- Improved playback queues, offline queries and home updates. Chapter scrolling stays within the panel and the lower playback overlay is lighter.

## Update notes

- Each item counts once by its last play date and runtime or resume position. Replays can move items to another year. Local tracking is separate.
- This Android TV prerelease uses version code 100097 and supports ARM64 and ARMv7.

# JMS 0.12.1-jms.84

## Changed

- Ambient light follows playback automatically when enabled. Adjust the intensity, spread or side-only lighting without choosing an interval.

## Fixed

- A single black sample keeps the previous color to reduce flicker. Sustained black scenes still fade out.

## Update notes

- Use the TV installer for both Android TV and Google TV. The phone app has a separate download.

# JMS 0.12.1-jms.82

## Added

- Turn off the top and bottom ambient glow while keeping the side lights. This preference stays on the device.
- Compatible players can compare the same segment with different lighting or subtitle settings, align ASS and SSA dialogue, adjust drift with two points and save local scene bookmarks.
- Preview the likely playback method from a movie or episode. Optionally rewind a few seconds when resuming after at least six hours.
- Sync follows, rewatch progress and enabled series audio and subtitle preferences through Jellyfin on participating devices.
- Watch Together members can share round-trip time, drift and buffering for the current video. Sharing resets on video change.
- Customize home sections and pin series. Followed shows gain a countdown, optional notifications and a confirmation step for missing episode reports. Compatible devices can preload one to three episodes with a storage limit.

## Changed

- Limited home image prefetching and improved ambient sampling and remote handoff checks. JMS rechecks the target when the playback session changes.

## Update notes

- Device sync is off by default. Bookmarks and performance settings stay local. Actual playback depends on the file, device, server and network.
- Episode alerts are checked on the home screen. Playback comparisons and subtitle timing depend on the player, available subtitle sources and video type.

# JMS 0.12.1-jms.81

## Added

- Playback diagnostics suggest possible causes of buffering or dropped frames. Sustained drops reduce ambient lighting in steps. Effects recover when playback stabilizes. A performance-first option is also available.
- Remember audio, subtitles and timing by series. Choose a spoken line to adjust timing on supported text tracks.
- Tap the bell on a series to follow its weekly schedule, new arrivals and possible gaps. View monthly watch time, yearly totals and top genres on this device.
- Watch Together adds readiness, reactions and host-proposed controls. Restrictions apply only to JMS members who accept them.
- Continue playback from another JMS device. Compatible remotes can adjust audio, subtitles, timing and quality.
- On devices with offline downloads, optionally fetch the next episode after finishing one. Cleanup is off by default and limited to watched smart downloads.

## Changed

- Improved adjacent artwork preloading, seek previews, directional key repeats and controller hints.

## Update notes

- Cross-device controls and Watch Together depend on server permissions, connectivity and compatible clients. Check both devices if a transfer is unconfirmed.
- New arrivals are checked on the home screen. Local viewing statistics start when enabled and can be turned off or cleared. Private sessions are excluded.
- Line-based timing on the native TV player currently supports external SRT. Enable per-series track memory in Settings to use it for future selections.

# JMS 0.12.1-jms.79

## Added

- In Settings → About, enable “Periodically check for updates” and choose “Automatically download updates”. JMS can download TV updates while the app is open and idle on unmetered Wi-Fi or Ethernet.
- Automatic downloads stop when you start playback, join SyncPlay, leave JMS or switch to an ineligible network.

## Update notes

- Automatic downloads default to off. JMS verifies the downloaded file and you choose when to install it. Versions you skip or defer stay out of automatic downloads for the rest of the session.

# JMS 0.12.1-jms.78

## Added

- After enabling basic reports in Settings → About, you can opt in to extended diagnostics to help identify errors, slow frames and delays when switching screens.
- Playback reports can include the playback method, decoder type, subtitle format, buffer level and dropped frames. SyncPlay reports can include timing drift before correction and reconnection outcomes.

## Update notes

- Updating does not enable extended diagnostics. Reports exclude accounts, titles, room codes and device identifiers. You can switch back to basic reports or turn reporting off at any time. Switching accounts or receivers requires new consent.
- Update the diagnostics receiver before enabling extended reports. Older receivers cannot accept the new fields.

# JMS 0.12.1-jms.77

## Added

- In Remote control, turn on “Allow this account to control this device” and keep JMS in the foreground. On a phone signed in to the same server and account, open a movie or episode, select “Play on another device” and choose your TV. The TV can start from the home screen. Your phone takes over as the remote once playback is confirmed.
- Start a SyncPlay room from a title or join one from the room list or with a six-digit code. The host can change titles or play the next episode. Members can see the estimated playback offset. SyncPlay pauses regular remote commands and keeps your usual player preference.

## Fixed

- Fixed an issue that could prevent Android TV from creating a SyncPlay room.

## Update notes

- Android TV and Google TV share a universal ARM APK. Choose Update to retain accounts and settings, then open JMS once. To start playback from your phone, update it to a version that supports selecting a title for another device.

# JMS 0.12.1-jms.76

## Changed

- JMS reads the current account’s new settings first. If you haven’t saved any yet, it copies your previous playback preferences and leaves the originals intact.
- JMS now maintains the player and picture-in-picture sources in its own repository. The package versions are unchanged.

## Update notes

- Android TV and Google TV share a universal ARM APK. Choose Update to keep your accounts and settings, then open JMS once to register background notifications again.

# JMS 0.12.1-jms.75

## Fixed

- Press Down on the home screen to reach Continue Watching without the featured title overlapping the JMS logo or navigation tabs. Returning to the top restores the full backdrop.
- Category headings and posters no longer show through the filter and playback controls as you scroll through Movies, Anime or Series. The toolbar background now adjusts to larger text sizes.

## Update notes

- Android TV and Google TV share a universal ARM APK. Choose Update on the TV to keep your accounts and settings when upgrading.

# JMS 0.12.1-jms.74

## Fixed

- Movies and series without artwork now use a landscape placeholder so their titles stay inside the card.
- Two-line Continue Watching cards reserve room for the remaining minutes when you increase the text size.
- In the Seerr season picker, press Up from Close while Submit is disabled to scroll to the first selectable season.

## Update notes

- Android TV and Google TV share a universal ARM APK. Choose Update on the TV to keep your accounts and settings when upgrading.

# JMS 0.12.1-jms.73

## Added

- Choose Rewatch on a series or season page, or accept the prompt when replaying a completed series. Next Up includes episodes you have already watched.
- When you sign in to JMS, it tries to connect to your linked Seerr account in the background. JMS checks and restores the matching session when you reopen the app or switch accounts.
- Open How to use JMS from More or Settings. Scan the QR codes under About to view the TV source code or report an issue.

## Changed

- Home, details, settings and playback controls now share a consistent TV layout. Press Back during a seek preview to keep the previous playing or paused state.

## Update notes

- Rewatch progress is local to each device, server and account. Your original watched status is preserved.
- Seerr may require manual verification if its server identity cannot be confirmed or an expired session cannot be restored.

# JMS 0.12.1-jms.72

## Added

- The TV home screen uses full-width featured artwork with remote shortcuts to Resume Video and Show Details. Movies, Anime, and Series use a four-column layout, and media details share the same visual style.
- The Jellyfin account avatar in the top-right corner opens the redesigned two-pane Settings screen.

## Fixed

- Movies, Anime, and Series share the search button in the top-right corner. Their existing library filters and library picker are available on each page.
- The top navigation retains remote focus while Favorites loads. In Settings, a white border marks the focused row.

# JMS 0.12.1-jms.71

## Added

- Playback Info in the native TV player separates the source from the video currently being decoded. It shows the playback method, video format, decoder, buffered time, and dropped frames where available.
- The TV subtitle menu lets you move client-rendered ASS and supported external SRT subtitles earlier or later, or reset the offset with the remote. Server-burned subtitles follow the video picture.
- Pressing Back on the TV home screen opens an exit confirmation. Cancel restores the focused card and scroll position.

## Fixed

- TV checks its configured Jellyfin server when it resumes and retries a transient failure once.
- Moving focus to an already visible home card keeps the row in place. Featured titles and details transition gently. Low-resource TVs request smaller featured artwork and use fewer overlapping fades.
- TVs without hardware AV1 decoding choose a compatible playback format for higher-resolution AV1. Low-resource TVs also use a lower default video-transcode bitrate limit.
- TV ASS rendering supports up to 1080p. Synchronized ambient light softly extends colors from different parts of the video edges into the black bars and holds the glow while paused.
- The TV navigation labels Anime and Series follow the app language.

# JMS 0.12.1-jms.70

## Added

- TV settings now include Ambient Light. It samples the video to light the bars around the picture. You can adjust the intensity and spread.

## Fixed

- The native TV player renders ASS subtitles at the current playback position. It allocates fewer subtitle bitmaps when opening a video and retains ASS styling and animation.
- Reduced repeated player initialization and duplicate playback updates on TV.

## Known issues

- ASS playback performance on a physical Chromecast with Google TV 4K still needs verification.

# JMS 0.12.1-jms.69

## Changed

- The TV home screen has separate Anime and Series tabs. Each tab shows titles from the corresponding libraries available to your account.

## Fixed

- Switching subtitles or selecting Off during transcoded playback resumes the video at its current position. A paused video stays paused.
- When the server burns the selected subtitle into the video, the TV player suppresses its local copy so the same line appears only once.
- If the system installer rejects an update, JMS shows the failure and reports reasons such as insufficient storage when Android supplies them. JMS checks the installed version when you return.

## Update notes

- If your TV still shows an older JMS version after an update attempt, open this release's TV APK from a USB drive and choose Update to keep your sign-in and settings.

# JMS 0.12.1-jms.68

## Fixed

- Returning from Series to Home with the remote now keeps focus on Home. Moving a pointer over a tab also moves focus to it.
- Movies and Series now show matching titles from your available libraries when opened and load more as you scroll.
- Moving up from a home-screen row to Resume Video or Show details brings the featured artwork back into view.
- External ASS subtitles can now be displayed in the native TV player. Selecting a subtitle when several tracks are available targets the chosen track.

## Update notes

- If you use TV version .67, enable prerelease updates in settings and check for updates.

# JMS 0.12.1-jms.67

## Changed

- The TV home screen features full-width artwork with shortcuts to play a title or open its details. The top navigation offers Home, Movies, Series and Favorites.
- The remote highlights the selected cover as you browse. Returning from title details restores focus to the same cover.
- The on-demand TV player displays playback progress and remaining time.

## Known issues

- Remote control and playback on physical TVs still need testing.

## Update notes

- Android TV and Google TV use the same universal APK for 32-bit and 64-bit ARM systems running Android 7.0 or later. If you already use TV version .66, enable prerelease updates to receive this version.

# JMS 0.12.1-jms.66

## Added

- Remember primary and secondary subtitle timing independently. JMS restores the saved offset when the same account plays the same edition and subtitle track again.
- Open Watch Together from the expanded TV navigation bar with a remote. Focus returns to the entry when you go back.

## Changed

- Refreshing My Requests in Seerr keeps resolved titles and only looks up new or previously failed items. Each account and language has its own titles.
- The Linux update page identifies the configured Flatpak source, links to GitHub prereleases and explains how to choose a signed installer.

## Fixed

- Offline downloads show as queued immediately and can be cancelled before the transfer starts. Selecting the same download again reuses the queued task.

## Known issues

- This is a prerelease. Physical TV remotes, offline downloads and playback on devices, and in-place desktop upgrades still need device testing.

# JMS 0.12.1-jms.65

## Changed

- Failed offline downloads can be retried, and finished tasks leave the sidebar download count.

## Fixed

- Restarting JMS preserves partial files for paused downloads. Download setup and desktop worker logs omit authenticated URLs.
- Stopping a video preserves its position before the player resets. Cancelling while a video is opening prevents the pending load from starting playback later.
- Joining Watch Together from Home can open the room video after clock synchronization recovers. Room guidance now reflects the account's permission to create rooms.

## Known issues

- This is a Linux prerelease. Cross-account synchronized playback on physical devices still needs verification.

# JMS 0.12.1-jms.64

## Changed

- Home keeps playback actions easy to tap, and media details use a shorter header when backdrop artwork is missing. Settings, library and sign-in controls adapt to narrow screens and larger system text.
- Downloaded episode rows keep episode numbers and download controls visible at larger text sizes. Chapter and playback controls fit in landscape, and MPV's single and dual plain-text subtitle overlays clear the playback toolbar.

## Fixed

- Opening downloaded series details while offline could leave the loading indicator onscreen. Seasons and episodes now follow their numeric order, and offline playback continues through completed downloads in that order.
- The Windows installer's file properties now show the application's numeric version.

## Known issues

- This is a prerelease. In-place upgrades and airplane-mode playback on a physical Android device still need verification.

# JMS 0.12.1-jms.63

## Changed

- Integrated Fladder 0.12.1 translations and MPV looping updates.

## Fixed

- Play downloaded files directly when offline. If a Jellyfin request fails and finds a local copy, the player opens it without asking the server to start a stream.
- Offline TV playback chooses downloaded episodes and skips pending or deleted files. Switching to an unavailable video clears the buffering state.
- Android's native player opens downloaded videos and external subtitles whose filenames include characters such as `#` and `%`.

## Known issues

- Windows users can download the installer from the release page if the in-app update check fails.
- This is a prerelease. Playback in airplane mode and upgrades on physical Android devices still need device testing.

# JMS 0.12.0-jms.62

## Fixed

- Fixed media details such as series and episodes showing a gray screen with only the toolbar.
- Movies without subtitles now show available versions and audio tracks.
- Fixed a blank General pane when opening desktop settings without specifying a tab.

## Known issues

- This is a prerelease. Upgrades on physical devices, notification permissions, biometric unlock, and Quick Connect still need device testing.

# JMS 0.12.0-jms.61

## Added

- Home now features one title at a time with a play or resume action. Enable the classic interface in the theme settings to switch back.

## Changed

- Search suggestions use more screen space on phones and show the title, media type and year. Library search, filters and scanning are within reach on the mobile toolbar.
- Media details show the selected version, audio and subtitles. These controls wrap at larger text sizes. Desktop settings identify the active category, and mobile settings keep the title and back button visible while scrolling.

## Fixed

- Pressing Enter on a highlighted search suggestion opens the title. The Home detail and play actions can be reached separately with a keyboard or screen reader.
- Player settings open while account preferences are loading. Series with no production year no longer show a null value.

## Known issues

- This is a prerelease. The interface has been exercised in Flutter tests. Physical-device use, in-place upgrades and search latency on a live server still need verification.

# JMS 0.12.0-jms.60

## Added

- Pin a saved library filter to Home. Each row previews up to 12 items and opens the complete list when selected.

## Changed

- Integrate the Fladder 0.12.0 upstream baseline and Flutter 3.50.0.
- Load favourites by media type and include favourites from libraries hidden in Home's latest-items section.
- Page global search and favourites results. Load the selected library when switching libraries.

## Fixed

- Replay offline viewing data only to its original account and server. An older acknowledgement cannot overwrite a newer local update.
- Preserve paused download data across restarts. Queue media before fetching optional thumbnails and store same-named subtitle tracks separately.
- Wait for a timeline seek to finish before resuming, and discard stale callbacks after leaving playback or a room.

## Known issues

- This is a prerelease. Physical-device resume, in-place upgrades and cross-device playback still need acceptance testing. Older offline records without a verified source remain pending.


# JMS 0.11.1-jms.59

## Fixed

- Revoke stale remote control immediately when receiving is disabled or disconnected, preventing unfinished player operations from updating newer state.
- Reject new commands as temporarily unavailable after re-enabling receiving until an outstanding player operation settles, then restore availability.

## Known issues

- This is a test release; physical Android, Windows, Linux, Steam Deck, Tesla, real Jellyfin and previous-version upgrade acceptance remain incomplete.
- Automated tests do not establish physical playback, GPU, audio, Flatpak Portal or cross-device acceptance.

# JMS 0.11.1-jms.58

## Added

- Add same-account JMS device control from a phone, including device selection, play, pause, seeking and primary subtitles.
- Receiving is off by default and requires explicit opt-in; closing the panel preserves the current opt-in, while restarting the application turns it off.

## Changed

- Bind remote commands to the device, item, media source and playback occurrence, rejecting expired, duplicate, foreign-account and stale-device input.
- Distinguish sent commands from receiver confirmation, keeping timed-out results unknown without automatically replaying a possibly completed action.

## Fixed

- Prevent old asynchronous operations and progress reports from overwriting new state after account changes, replacement playback, stopping or disabling receiving.

## Known issues

- Remote control acceptance on real Jellyfin, a physical phone and a Tesla browser remains incomplete; two-browser verification is not vehicle acceptance.
- Both clients need a JMS build supporting this remote protocol; only already-playing video and primary subtitles are controlled, and the receiver should remain open and active in the foreground.
- Existing Web ASS, SSA, bitmap, burned-in and HLS subtitle limitations still apply, while native playback retains its existing subtitle path; remote control adds no format support, background service or ability to wake a suspended app or browser.
- Physical Android, Windows, Linux and Steam Deck remote control, GPU, audio and real-media acceptance remain incomplete; Flatpak Portal, previous-version upgrades and physical cross-device SyncPlay require separate acceptance.

## Update notes

- The original .58 release updated Web only, without Android, Windows or Linux packages; native catch-up preparation on 2026-11-03 keeps 0.11.1-jms.58+67, does not redeploy Web, and has not published native candidates.
- The Android candidate is planned as a test-key prerelease and cannot serve as an upgrade signed with the existing production key; Windows Setup remains unsigned; the Linux candidate is planned as a signed TEST with the formal Flatpak origin and automatic-update feed unchanged, subject to actual signing and publication records.
- Receiving pauses during SyncPlay so room synchronization and remote control remain separate; account settings and existing subtitle fixes are preserved.

# JMS 0.11.1-jms.57

## Fixed

- Keep a failed Web subtitle selection distinct from Off, confirm the applied selection at playback startup, and allow another selection after a failure.
- Bind video and subtitles to the same media source identifier and stream index to avoid selecting the wrong subtitle when multiple sources arrive in a different order.
- Confirm a replacement Web subtitle has loaded before removing the previous track, preserve the current subtitle on failure, and guard repeated input, dismissed menus, and stale playback sessions.

## Known issues

- Tesla vehicle and real two-device SyncPlay acceptance remain incomplete; the original Traditional and Simplified Chinese mismatch has not been confirmed on the vehicle.
- Web text subtitles support SRT and VTT; ASS, SSA, bitmap, burned-in subtitle and HLS limitations remain, while native ASS and SSA paths are unchanged.

## Update notes

- This version updates the Web application and does not include Android, Windows, or Linux installation packages.
- SyncPlay retains room synchronization and reload guards without independently changing the group stream after a subtitle selection failure.

# JMS 0.11.1-jms.56

## Fixed

- Fixes SyncPlay waiting loops after subtitle changes when temporary renderer idle is mistaken for insufficient buffering, while preserving real cache-wait and stale-event protection.
- Touch player backgrounds toggle the controls, which hide after ten idle seconds; held interactions and open menus keep controls available.
- Failed home refreshes preserve existing content and allow retry, while stale responses cannot overwrite newer state.
- Fixes animation and focus-resource cleanup after horizontal scrolling is cancelled or its page closes.

## Known issues

- Physical native decoding, live two-client Jellyfin, Steam Deck and Flatpak Portal acceptance remain incomplete.
- Android stable releases remain subject to version-specific device and signing acceptance.

## Update notes

- The Windows installer is unsigned; Linux test packages do not change the production Flatpak update origin.
- SyncPlay continues to coordinate manual chapter and segment seeks through the room, with per-device automatic skipping disabled during group playback.

# JMS 0.11.1-jms.55

## Fixed

- Touch player backgrounds toggle the controls, which hide after ten idle seconds even when paused; held interactions and open menus keep controls available.
- Failed home refreshes preserve existing content and allow another attempt, while stale responses cannot overwrite state after navigation or a newer refresh.
- Fixes animation exceptions after horizontal scrolling is cancelled or its page closes, and cleans up focus resources owned by the list.

## Known issues

- Older Android installations that include test releases may still be unable to retrieve updates because historical releases have incomplete update metadata.
- Linux Portal upgrades, physical Steam Deck operation and touch on physical devices still require validation in the corresponding environments.
- SyncPlay continues to coordinate manual chapter and segment seeks through the room, with per-device automatic skipping disabled during group playback.

## Update notes

- This candidate preserves historical releases and the existing signed Linux update origin, without automatically changing the production origin.

# JMS 0.11.1-jms.54

## Added
- Adds Previous Chapter and Next Chapter controls using video chapter metadata, with Steam Deck navigation hints.
- Adds separate Off, Prompt only and Auto skip choices for opening and ending segments; prompts are the default and require explicit server start and end markers.
- Uses one JMS launcher on Linux and Steam Deck, with automatic interface selection and manual Desktop or Handheld preferences.

## Fixed
- Keeps mobile Web controls available during touch interaction, menus and fullscreen transitions.
- Prevents repeated automatic skips after manual replay, duplicate playback events or mode changes, and keeps prompts from stealing focus.

## Known issues
- SyncPlay uses manual chapter and segment seeks coordinated by the room; automatic skipping is disabled for individual participants.
- Servers without reliable media-segment markers do not show opening or ending prompts; ordinary video chapters remain available.
- Recovery after a denied SyncPlay media request remains a known limitation.
- Physical Steam Deck Gaming Mode detection and KDE or Steam menu-cache behavior after upgrading an older version still require device validation.

## Update notes
- Hides the legacy Steam Deck launcher while preserving existing Steam shortcuts and --handheld activation; user-created shortcuts are not deleted.
- Linux and Steam Deck retain the existing signed Flatpak update origin, with installation confirmed by the system.

# JMS 0.11.1-jms.53

## Fixed
- Retries one failed early renderer initialization when playback is explicitly requested; concurrent requests share that retry and user stop prevents stale playback.
- Records fixed, redacted startup failure phases and keeps the first failure class distinct from a retry failure.

## Known issues
- Physical Steam Deck playback and GPU combinations still need device validation. This candidate is not a stable release.

# JMS 0.11.1-jms.52

## Windows
- Adds an explicit, validated isolated profile directory for diagnostic startup of the normal Windows binary. Ordinary startup keeps the existing installation and profile behavior.
- Keeps settings, accounts, databases and caches inside that directory; isolated startup blocks native Seerr persistence and system integrations, and cannot launch a new process with the normal profile.

# JMS 0.11.1-jms.51

## Fixed
- Keeps a successfully opened Flatpak Portal monitor waiting for meaningful update or current-state evidence when no notification has arrived.
- Shows an error and keeps retry available after an actual Portal opening failure, without treating an unreported state as up to date.

## Known issues
- Physical Steam Deck devices, SteamOS Gaming Mode and real hardware combinations still require validation.

## Update notes
- Linux and Steam Deck continue using the signed Flatpak update origin, with installation confirmed by the system.

# JMS 0.11.1-jms.50

## Fixed
- Waits for the latest renderer initialization and prevents stale loads or routes from replacing newer requests.
- Shares pending native stop operations while preserving cancellation and sleep timer intent.
- Keeps unattributed native messages as diagnostic context instead of treating them as confirmed current-playback failures.

## Known issues
- SteamOS, physical controllers and GPU network playback still require device validation.
- Cross-device synchronization and all hardware combinations have not been fully verified.

## Update notes
- Linux and Steam Deck share the signed update origin, with installation still confirmed by the system.

# JMS 0.11.1-jms.49

## Added
- Adds Flatpak Portal update checks, installation confirmation and progress, with automatic checks following the saved preference.
- Linux and Steam Deck share the app ID and stable branch while retaining desktop and handheld launchers.
- Keeps playback active after installation and offers reopening after playback ends; updates that add permissions use the system software center.

## Fixed
- Preserves explicit leave intent during reconnection and releases local playback while room departure is awaiting confirmation.
- Preserves the latest player loading state and performs at most one initial room-position correction to avoid repeated seeks.

## Known issues
- Cross-device synchronization, physical Steam Deck, SteamOS Gaming Mode and native analog input have not been fully verified.
- The existing Windows HDR10-to-SDR correction remains, while other HDR formats and all display hardware combinations have not been fully verified.

## Update notes
- Flatpak updates require the configured signed JMS origin; existing standalone installations must first confirm their origin and public-key trust.

# JMS 0.11.1-jms.47

## Added
- Open Watch Together from the home screen or side navigation without first playing an arbitrary video.
- Added directional controller navigation, visible focus and handheld layouts while retaining keyboard, mouse and touch input.

## Changed
- Windows mouse-wheel input accumulates into short continuous scrolling animations and responds immediately to direction changes.
- Watch Together adjusts prebuffering and recovery using actual media buffers, with clear synchronization state while a slow participant catches up.
- Windows uses an installer, Android retains the established production package signature, Arch-based Linux uses a native package, and Steam Deck uses a user-scoped Flatpak installation entry.

## Fixed
- Failed or missing movie details now offer retry and back instead of a blank page; retry waits for the bounded connection check.
- When Linux cannot read system network status, use a bounded server reachability check instead of forcing media detail requests into offline caches.
- Corrected HDR10-to-SDR conversion in the Windows software renderer without applying another conversion to SDR or inapplicable media.

## Known issues
- Controllers on Linux and Steam Deck currently require Steam Input keyboard mappings for directions, confirm and back; native analog axes are not implemented.
- Some account and server combinations may still be unable to find a Watch Together room; network conditions, transcoding and device performance affect cross-device synchronization, and not every scenario has been accepted.
- The Windows installer still has no publisher code signature; other HDR formats, physical Steam Deck hardware and all hardware combinations have not been fully verified.

## Update notes
- Older clients with test releases enabled may encounter incomplete update data; turn that option off temporarily or download the production installer once from the relevant platform release page.
- The production Android package differs from the previous .dev test app; update with the installer for the relevant platform to retain existing accounts and settings.
- On Steam Deck, open the Flatpak installer in a supporting software center in Desktop Mode; disabling SteamOS read-only protection is unnecessary, and a standalone bundle does not imply a configured automatic-update repository.

# JMS 0.11.1-jms.45

## Added
- Watch together with separate accounts on the same Jellyfin server. Create a room in the video player or enter its six-digit code to synchronize playback, pause and seeking.
- View participants and connection status, coordinate buffering, reconnect to confirm room state, and leave a room.

## Changed
- Watch Together uses normal playback speed and the Jellyfin room queue. Each participant can choose their own audio track, subtitles and volume.
- Switching accounts or servers ends the previous synchronization connection so stale commands cannot affect playback under the new account.

## Fixed
- Improved Watch Together connection compatibility with Jellyfin servers that do not enable legacy authentication.

## Known issues
- Watch Together requires separate accounts on the same Jellyfin server, access to the video and SyncPlay permission. Cross-server rooms, anonymous viewers, offline videos, music, live TV, Android TV and the manually selected Native player are not supported.
- Synchronization depends on network latency, transcoding and device performance. The Windows app and installer do not yet have a publisher code signature.

## Update notes
- The six-digit code locates a Jellyfin room; it is not a password or private-room protection. Other authorized clients on the server may still list the room. Each participant streams directly from Jellyfin without sharing login credentials.
- Open an online video before selecting Watch Together in the player. Closing the room dialog keeps the connection; select Leave room or close the player to leave.
- Prerelease updates are available for Android, Windows x64 and EndeavourOS/Arch x86_64. Upgrade over the existing installation to retain accounts and settings. After the private Web app updates, use a normal refresh to load the new version.

# JMS 0.11.1-jms.44

## Changed
- The Traditional Chinese interface now uses bundled Noto Sans TC with consistent heading, body and button weights across platforms.
- Refined line height and letter spacing make Chinese and English content easier to scan while preserving system text scaling.

## Fixed
- Details and playback screens retain the current language's typeface when colors are derived from movie or music artwork.

## Known issues
- The Windows app and installer do not yet have a publisher code signature.

## Update notes
- Fonts are included with the app and require no separate installation or online download. These changes apply to the interface; subtitles continue to use their existing settings.
- Prerelease updates are available for Android, Windows x64 and EndeavourOS/Arch x86_64. Upgrade over the existing installation to retain accounts and settings. After the server updates the Web app, use a normal refresh to load the new version.

# JMS 0.11.1-jms.43

## Added
- Enter subtitle offsets directly in seconds during playback, with two decimal places such as `0.01` or `-0.05` seconds.
- Adjust subtitle timing with a slider and apply it when released. Primary and supported secondary subtitles can be adjusted separately, from −60 to +60 seconds.

## Changed
- Subtitle offsets and adjustment buttons now use seconds. Move subtitles earlier or later in 0.01-second steps, or reset the offset to zero.

## Fixed
- Typing an offset or using the slider with a keyboard no longer triggers playback, seeking, volume or screenshot shortcuts.
- Failed offset changes restore the last confirmed display value. Switching media or making a subtitle track unavailable clears unapplied input and slider previews.
- On mobile, the subtitle timing panel stays above the keyboard and supports scrolling.

## Known issues
- Subtitle timing controls require MPV. Android TV and the manually selected Native player are not yet supported. Android and Web support primary subtitle timing only.
- ASS/SSA subtitles with effects and bitmap subtitles use native single-subtitle mode. The Web app supports text subtitles that it can load; subtitles burned into the video cannot be adjusted.
- The Windows app and installer do not yet have a publisher code signature.

## Update notes
- Prerelease updates are available for Android, Windows x64 and EndeavourOS/Arch x86_64. Upgrade over the existing installation to retain accounts and settings.
- After the server updates the Web app, use a normal refresh to load the new version.

# JMS 0.11.1-jms.42

## Added
- Open the subtitle timing panel during playback to move subtitles earlier or later in 100 ms steps, within a range of ±60 seconds. Offsets can be reset to zero and reset automatically when switching media.
- Native MPV can display two text subtitle tracks at once, with the secondary subtitles shown in a smaller font below the primary subtitles. Players with the required support can adjust the timing of each track independently.
- Discord playback presence on Linux supports sharing public cover artwork. Sharing playback status, media titles and cover artwork each requires separate consent.

## Changed
- The Web app uses the service configuration supplied by the website deployment. Server URL input, server discovery and the website entry configuration editor are hidden. Username/password login and Quick Connect remain available.
- If the website's service configuration is temporarily unavailable, the app shows a retry prompt and retains existing accounts and settings.

## Fixed
- Fixed loading of SRT text subtitles in the Web app, with primary subtitle timing adjustments applied immediately during playback.

## Known issues
- Subtitle timing controls require the MPV player option. Android TV and the manually selected Native player are not yet supported. The bundled MPV backend on Android supports primary subtitle timing only.
- ASS/SSA subtitles with effects and bitmap subtitles use native single-subtitle mode. The Web app supports text subtitles that it can load; subtitles burned into the video cannot be adjusted.
- The Windows app and installer do not yet have a publisher code signature.

## Update notes
- Prerelease updates are available for Android, Windows x64 and EndeavourOS/Arch x86_64. Keep existing accounts and settings; do not uninstall the app or clear its data.
- After the server updates the Web app, use a normal refresh to load the new version.
- Discord sharing is off by default. Media titles and cover artwork are not shared without separate consent.
