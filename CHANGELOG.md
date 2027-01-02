
# Changelog

## Unreleased

- Added a Nix flake with a `trmnlp` package for NixOS systems, a development shell whose gems come prebuilt, and a CI check that keeps the flake's gemset fresh.
- Moved the development and test gems in the Gemfile into a `group :development, :test do` block, so `bundle install --without development test` installs only what the commands need.

## 0.36.0

- Replaces the preview with a new experience that shows all four layouts, fit and zoom controls, and side-by-side HTML and PNG previews.
- The workspace uses the TRMNL glyph and groups Fit and 1:1 below the zoom controls. Fit scales the visible layouts to the preview area.
- In the workspace, you can preview different devices, edit custom fields, and search across separate sections for plugin data and TRMNL variables.
- The Ruby preview server now returns `plugin_id` from `settings.yml` in `GET /api/config` so the workspace can show the ID alongside the plugin name.
- The workspace uses `PATCH /api/config` to save only the custom fields you change, preserving unset fields and existing YAML values.
- `trmnlp serve` opens the workspace in place of the old preview, at the same addresses: `/`, `/full` and the other layouts. It also shows a failed transform's error, the payload size and the OAuth connection, and **Custom fields** edits every field, adds one and removes one that `settings.yml` does not declare. `PATCH /api/config` replaces `POST`.
- The preview shows the whole PNG of a scaled device such as the TRMNL X (#376), and `trmnl.device.width` and `height` are the panel's own size in HTML and PNG, also in portrait, as on TRMNL.
- **Devices** in the preview draws the layouts on every TRMNL device at the same time.
- The preview marks a layout that cuts its text or draws a missing value such as `undefined`, with the checks of `trmnlp test`, and lists what it found.
- The layouts the preview draws together share one run of the transform per device, as one refresh does on TRMNL.
- `trmnlp` accepts a `custom_fields:` line with nothing after it in `.trmnlp.yml`. Before, it stopped with `undefined method 'transform_values' for nil`.
- Saving a custom field in the preview keeps the comments and layout of the rest of `.trmnlp.yml`. Before, it rewrote the whole file and deleted every comment in it. A file it cannot edit in place, such as one written as a single `{...}`, is still rewritten in full.
- `trmnlp test` checks a recipe about a quarter faster. The dark mode checks load each page once instead of three times, and the check for a blank screen counts pixels faster. The results are the same.

## 0.35.7

- `trmnlp serve` keeps the plugin's page apart from the preview around it, so a script in the markup or in polled data cannot read the plugin's settings or environment values from the preview. The page gets no `localStorage` or cookies there, as on TRMNL. In GitHub Codespaces, such a script can no longer save settings either.

## 0.35.6

- Security: a website you open while `trmnlp serve` runs can no longer run a script in the preview, change the custom fields, or read the environment variables of the `trmnlp` process. The preview printed text from its own address into the page, and saved custom fields for any website that asked.

## 0.35.5

- `trmnlp serve` connects to an OAuth provider that sends no `state` back, such as SolarEdge. Before, sign-in stopped at `OAuth state mismatch. Restart at /oauth/connect.`
- The Docker image ships puma 8.2.1 and rubyzip 3.10.1, which fix published security advisories.

## 0.35.4

- `trmnlp test` no longer calls text cut on a device the Framework scales, such as the TRMNL X, when all its letters show. The cut check measured each letter's ink in whole pixels and then scaled the rounding error up with the screen.
- `have_no_overflow` no longer reports a box on a device the Framework scales, such as the TRMNL X, when the box cuts only empty space, such as the letter-spacing after a last letter. It compared scaled positions with unscaled box sizes, and measured each letter's ink in whole pixels.

## 0.35.3

- `trmnlp test` no longer calls text cut when all its letters show inside the box. The cut check measured the width of each line by its layout box, which runs past the last letter by its letter-spacing and side bearing, so a word that fit with a few pixels to spare could fail. It now measures each letter's own ink.
- `trmnlp test` names cut or overlapping text that holds an emoji. Before, an emoji at the 40th character, where the name is shortened, was split in half, and the screen failed with `unexpected end of hex escape` in place of the finding.

## 0.35.2

- `trmnlp test --report` lays out examples and their screens side by side across the window, instead of one per row in a 1400px column. Each example lists its asset swaps once, collapsed, instead of once per screen.
- `trmnlp serve` scales a screen wider than the window down to fit it, such as the TRMNL Frame at 2560 by 1440. Before, only its top-left corner showed. The page inside keeps the device's size, so it lays out as on the device.
- `trmnlp serve` keeps the data below the preview highlighted and scrolling in its box after a poll or an edit. Before, the first refresh dropped the highlighting, and one long line in the data, such as a long string, widened the whole page.
- `trmnlp serve`'s HTML preview draws a recipe that sets its own `--pixel-ratio` at the scale that fills the preview frame, as the device does. A recipe that lays the TRMNL Frame out at 1280 by 720 and draws it at twice the size filled only the frame's top-left quarter, because the preview held every screen at a pixel ratio of 1. A device TRMNL scales, such as the TRMNL X, still shows at its CSS size.
- `trmnlp build` and `serve` draw markup with accented letters or dashes when the locale is not UTF-8, such as `LC_ALL=C`. Before, every page held `Liquid error: Invalid template encoding`.
- `trmnlp lint` reads markup and `settings.yml` with accented letters or dashes when the locale is not UTF-8. Before, it stopped with `invalid byte sequence in US-ASCII` before any check ran.

## 0.35.1

- A mock key in `trmnlp test` matches a url that holds a space, such as `'https://api.example.com/search?q=new york'`. Before, the text after the space was taken as a request body, so the url never matched its own mock and every screen drew the error state.
- `have_no_cut_text` and `it_behaves_like 'a publishable recipe'` pass a screen whose title bar is hidden or sits above the layout. Before, every text on such a screen counted as past the title bar.

## 0.35.0

- A mock key in `trmnlp test` can end with the request body after a space, such as `'POST https://api.example.com/search {"mode":"news"}'`, with `*` wildcards. A `tests/mocks.json` can now answer POST requests to one url that differ only in their body, such as one per option of a select. Before, they all got the first answer.
- `trmnlp lint`: `author_contact_method` no longer takes a link in the `author_bio` description to the site the plugin reads its data from as a way to reach the author. An email address, a GitHub link or a web link in their own keys still count.
- `trmnlp lint`: `custom_fields_values_spelled` reports markup or a transform that reads `custom_field_values`. TRMNL has only `trmnl.plugin_settings.custom_fields_values`, so the misspelled name is always empty and a setting that reads it does nothing.
- `trmnlp lint`: `no_style_restyling_framework` leaves font sizes in `.screen--frame` rules alone. They draw on the TRMNL Frame only, one fixed screen.
- `trmnlp lint`: `custom_fields_used` counts a field whose name the markup or transform builds, such as `line_{{ n }}` in Liquid or `` `email_${n}` `` in JavaScript, as used.
- `trmnlp lint`: `framework_elements_used` no longer counts the title in the title bar, which keeps the framework's size whatever the rest of the markup does. A class a Liquid variable or a script puts on an element counts when it names a size, such as `value--large`.
- `trmnlp lint`: `framework_elements_used` passes markup that draws no text, such as art made of images. Before, it asked an image-only recipe to use title, value, label or description.
- `trmnlp test` and `trmnlp build --width --height` keep the model's own width and height in `trmnl.device` on a portrait screen, as TRMNL does. Before, a portrait TRMNL X read `width: 1404, height: 1872`; TRMNL keeps `1872` and `1404` and sets `orientation` to `portrait`.
- `trmnlp test` sets `trmnl.device.orientation` to `portrait` on a portrait screen, as TRMNL does. Before, it was always `landscape`, so a view that checks `trmnl.device.orientation` drew its landscape layout on TRMNL X portrait.
- `trmnl.transform(device:)` in `trmnlp test` gives the transform the device it asks for. Before, every transform saw a TRMNL OG at 800x480 in `trmnl.device`, whatever device the example named.
- `it_behaves_like 'a publishable recipe'`: each option screen also fails when its transform raises or when a request it makes has no mock, and every screen fails when it draws "Large payload received". Before, an option screen that drew its error state or no data passed.
- `it_behaves_like 'a publishable recipe'` fails a screen whose text a box cuts, the screen's edge hides or the title bar covers, with the new `have_no_cut_text` matcher. Text cut on purpose with an ellipsis or `data-clamp` passes. Before, a list row cut in half by the title bar, or a number cut at the right edge of its box, passed.
- `it_behaves_like 'a publishable recipe'` fails a screen whose layout draws nothing, with the new `have_ink` matcher. Before, a blank screen passed every check. Each screen now takes its PNG, which adds the capture time to each example.

## 0.34.1

- The `random_number` filter works in `serve`, `build`, `test` and `lint`, as on TRMNL. Before, `{{ 0 | random_number: 1, 20 }}` drew 0 on every screen, so a recipe that picks a random item drew only its first one, and lint called the filter unknown.

## 0.34.0

- `trmnlp test --report` writes `og-vs-x-<view>.png` for the quadrant and half views too, not only `og-vs-x.png` for the full view, when the tests drew that view on TRMNL OG and TRMNL X in landscape.
- Third-party plugins: a `third_party:` block in `.trmnlp.yml` with the plugin's `plugin_markup_url` makes `serve`, `build` and `test` post the same form TRMNL posts (`user_uuid` and the `trmnl` variables for the device being drawn, with an optional Bearer token) and draw each view from the markup, `shared` and `merge_variables` the plugin answers with. One answer draws every view, as one TRMNL refresh does.
- `trmnlp build --png --width --height` draws the page as the TRMNL model of that size, in landscape or portrait, as `trmnl.render(device:)` does. Before, `--width 1872 --height 1404` drew an 800x480 page in the corner of the PNG, and `trmnl.device` still said 800x480.
- `trmnlp build --png --palette <id>` and the `trmnlp serve` picker draw the PNG in the device's palette, as TRMNL does: a color palette such as `color-4bwry` or `color-6a` holds only that panel's inks, `color-12bit` keeps 16 levels a channel and `color-24bit` keeps the capture, and a gray palette such as `gray-4` sets the gray count. A page that asks for `image-dither` gets TRMNL's brightness boost and Floyd-Steinberg dither. Before, every PNG held gray steps whatever the palette. A palette id TRMNL does not have stops `build` and the preview with the ids it has.
- `have_no_overflow` passes text hidden for screen readers, in a box whose `clip-path: inset(50%)` or `clip: rect(0 0 0 0)` leaves nothing of it, as Tailwind's `sr-only`, Bootstrap's `visually-hidden` and FullCalendar's day labels hide it. Such text draws nothing, but its 1px box cuts it, so every screen of a recipe using one failed.
- `trmnl.render` takes `text_scale:` and `scale:`, and `trmnlp serve` has a Text Scale and a Scale picker. Text Scale is the setting a device owner or a playlist item picks on TRMNL, so a recipe can now be checked at `text_scale: 'large'` and `'xlarge'`, the sizes its owners draw it at. Scale sizes text and layout; TRMNL applies it itself, today only `xxsmall` for a 3x3 mashup cell, and an owner cannot pick it. `regular` adds no class, as on TRMNL.

## 0.33.1

- The Docker image draws Hindi, Bengali, Tamil, Thai, Tibetan and other Indic text, which showed as empty boxes. It now has the same fonts TRMNL renders with, and keeps DejaVu as the default font.

## 0.33.0

- The Docker image draws Japanese, Chinese and Korean text. It had no CJK font, so that text showed as empty boxes. It now has `fonts-noto-cjk`, the same font TRMNL renders with.
- `trmnlp lint` reports markup whose `<style>` block draws all the text with no framework element (title, value, label or description), so the text keeps one size on every screen. The rule ID is `framework_elements_used`.

## 0.32.3

- The poller refuses a polling URL line that TRMNL refuses, before it sends a request, and gives TRMNL's reason. A line that is not a complete http(s) URL, such as `h` or `//example.com`, has no host because a field it needs is empty, still has a `{{` or `{%`, or has a space or a non-ASCII host. Before, such a line could wait 10 seconds or fail with a connection error that did not say what was wrong.

## 0.32.2

- The Docker image starts again. The 0.32.1 image kept the X display lock from its build in `/tmp`, so the display never started and every command, such as `trmnlp serve` or `trmnlp test`, waited forever. Running with `--tmpfs /tmp` worked around it. A stopped container started again had the same problem, and now clears the lock before the display starts. If the display still does not start, trmnlp stops within 10 seconds and prints why, where it used to wait forever.

## 0.32.1

- `trmnlp test`'s publishable recipe fails a view that has no markup file and no shared markup. It drew only "Missing template", and passed. The message now names the file from the plugin folder, such as `src/full.liquid`, not the folders on your computer.

## 0.32.0

- `asset_overrides` in `.trmnlp.yml` replaces a literal URL, or a URL prefix ending in `/`, with a local file, a local folder or another URL, so a plugin can be previewed and tested with a local build of its own script, images or fonts before they are published. `trmnlp serve`, `trmnlp test` and `trmnlp build --png` serve the overrides from the asset cache; `trmnlp build` keeps the published URLs, and `--bundle-assets` copies the files next to the HTML. A test can set its own overrides, also as inline content, and `--report` lists every swap. `trmnlp serve` redraws when an overridden file changes, from a local folder or from another URL such as a bundler's dev server.

## 0.31.3

- The Docker image draws TRMNLMaps maps. Firefox on Linux gets a WebGL context only from an X display, so maps drew blank under `trmnlp test` and `trmnlp serve` in the image; it now starts Xvfb and allows software WebGL, as TRMNL's render boxes do.

## 0.31.2

- A transform whose `serverless_language` is not `node`, `python`, `ruby` or `php`, such as `javascript`, runs as node, as on TRMNL. Before, trmnlp looked for an interpreter by that name and failed with "No such file or directory @ rb_check_realpath_internal".

## 0.31.1

- A view with no `.liquid` file draws the shared markup alone, as TRMNL does when a recipe keeps all of its markup in shared. Before, trmnlp drew "Missing template" there, so `trmnlp test` showed a blank screen for a recipe that draws on TRMNL. A view with no file and no shared markup still says "Missing template".

- `trmnlp test` mocks the HTTPS requests of a Python transform on Python 3.13 and newer, which the Docker image ships. Before, Python 3.13 refused the test proxy's certificate ("Missing Authority Key Identifier"), so every request failed and the screens showed the transform's error path.

- A Python transform can `import requests`, as on TRMNL, where it is installed. When the Python on your PATH does not have it, trmnlp makes a virtual environment with it in `~/.cache/trmnl/python` the first time and runs Python transforms there. Before, such a transform failed with `No module named 'requests'` and `trmnlp test` drew its error screen. The Docker image now has it installed.

## 0.31.0

- `trmnlp test`'s publishable recipe draws the full view with each boolean field on and off, as `"true"` and `"false"`, the strings TRMNL saves. Before, only select fields were drawn with each option, so a recipe that breaks or goes blank with a switch off passed.
- `option_screens:` draws those options on the screens you name, such as `[{ device: 'og_png' }, { device: 'v2' }]` to try each one on the TRMNL X too. It defaults to the first screen, as before.
- `trmnlp serve`'s HTML preview draws a device TRMNL scales at its CSS size again, so a TRMNL X fits its 1040 by 780 frame. Since 0.16.0 it drew 1872 by 1404 and ran past the frame. PNG renders and `trmnlp test` are unchanged.

## 0.30.4

- `trmnlp lint` reports a margin, padding, gap or position class with a leading minus (`no_negative_spacing`), such as `-mt--2` or `lg:-top--1`. Tailwind writes negative values this way, but no Framework release defines a class that starts with a minus, so TRMNL ignores it and says nothing: an icon nudged up with `-mt--1` stays where it was.

## 0.30.3

- `trmnlp test` serves the Framework's stylesheets, scripts and fonts from a cache in `~/.cache/trmnl/assets`, downloaded from trmnl.com once and kept as long as trmnl.com says. A run no longer fails when trmnl.com is slow or down, as long as the files were fetched before; when a file is due for a refresh and trmnl.com cannot be reached, the copy on disk is used.
- `trmnlp test` also serves the Google Fonts stylesheet the Framework links for Inter, and its font files, from the same cache, asked for as Firefox asks so Google sends the same fonts. A test page now loads nothing from outside unless the recipe itself does.

## 0.30.2

- `trmnlp serve`'s HTML preview of a device TRMNL scales runs the page's scripts at the CSS size too, then shows the page at the device's size and stops its timers, as the PNG and the device do. Before, a table showed 8 of 20 rows on a TRMNL X where the device shows 15.

## 0.30.1

- A screen on a device TRMNL scales, as the TRMNL X or a Kobo, runs its scripts at the CSS size and is scaled only for the picture, as TRMNL does. Before, the scripts measured the scaled page, so a table cut rows the device shows (7 of 14 on a TRMNL X) and clamped text kept lines the device cuts.

## 0.30.0

- `trmnlp test` quits a Firefox that stopped answering before it starts a new one. The old geckodriver kept running until something killed it.
- `trmnlp test`'s dark mode check also fails a view where an image, SVG or canvas that shows something in light mode shows nothing in dark mode, such as a checkbox icon drawn in a fixed black, and names it. Before, a view lost to dark mode only when most of its content went, so one lost icon passed.
- `trmnlp test`'s check for text drawn over other text reads the pixels Firefox draws for each text, in place of glyph outlines estimated from font measurements. It now also fails a glyph that only touches the line next to it, such as the bottom of a quote's last line touching the name under it, which the estimates placed a few pixels off. Text that sits close without touching still passes.

## 0.29.0

- `trmnlp test` fails a screen that draws text over other text, or content text under the title bar, and names both texts, such as a name printed across the last line of a quote. Only glyphs that share inked pixels count, so a unit tucked against a number passes.
- `trmnlp test`'s publishable recipe group fails "has a mock for every request it makes" when the polling or the transform asks for a url no mock answers, and names each url without its query. Such a request is answered with status 599, so the screens drew the error state as if the API had failed. The matcher is `have_a_mock_for_every_request`.
- `trmnlp test` checks each view in dark mode on the TRMNL X: a view fails when its layout keeps less than half its content, as when text, lines or icons are drawn in a fixed black and stay black on the black screen. Pass `dark_mode_screen:` to the shared group to check another screen.
- `trmnlp test` fails a screen where the Framework clamped text whose full text fits on one line in the width its parent gives it, such as a chart title cut to `Egg Pric...`. It names the cut text and the full text.

## 0.28.0

- `trmnlp test`, `serve` and `build --png` close their headless Firefox when they exit. Each run left one running, with nothing left to stop it, and a loop of runs could fill memory and swap.
- `trmnlp lint` reports a custom field that sets how often the content changes (`no_refresh_rate_field`), such as a "New passage: Daily / Every 6 hours" select. The refresh rate and the playlist already decide that.
- `trmnlp lint` reports `<style>` rules that redo framework work (`no_style_restyling_framework`): `font-size` in px or pt (use the element sizes with `lg:` steps), `-webkit-line-clamp` (use `data-clamp`) and `@media (orientation …)` (use `portrait:`). CSS for SVG text and charts is left alone.
- `trmnlp lint` reports small gray text with no `1bit:` class (`gray_text_has_one_bit_class`), such as `label--small text--gray-30`. On a 1-bit screen it breaks up into dots; `1bit:text--black` keeps it readable.
- `trmnlp lint` reports a select option written as one quoted string, `'Voyager 1: voyager1'` (`select_options_split_label_and_value`). TRMNL saves such an option as its lowercased label, `voyager_1:_voyager1`, so the markup never sees `voyager1`.
- `trmnlp lint` reports a margin or padding class with a bracket value (`arbitrary_values_in_range`), such as `mt--[2px]` or `lg:px--[3px]`, and a bracket value in percent, such as `w--[40%]`. No Framework 3 release generates either, so TRMNL ignores the class and says nothing; margin and padding come only in spacing steps such as `mt--1` for 4px.
- `trmnlp lint` reports a screen prefix on a bare `title`, `label` or `description` (`framework_prefixes_exist`), such as `lg:title`. No Framework release defines one, unlike `lg:value`, so TRMNL ignores the class and the text keeps its size; the message names the prefixed base size, such as `lg:title--base`. A finding's location no longer also points at longer classes that start with it, such as `lg:title--small`.

## 0.27.0

- `trmnlp lint` reports a webhook recipe with no `copyable_webhook_url` custom field (`webhook_url_shown`), as TRMNL's recipe review does. Without it, people who install the recipe have no field to copy their webhook URL from.
- A release pinned in a plugin's `bin/trmnlp`, such as `IMAGE=trmnl/trmnlp:v0.24.0`, is used when another copy of the script is on the PATH as `trmnlp`. The plugin ran the PATH copy's image instead. To get the fix in an existing plugin, run `trmnlp init` there and overwrite only `bin/trmnlp`.
- `trmnlp version` says when it runs in Docker, and in which image, on a second line on stderr. The version stays alone on stdout.

## 0.26.0

- `trmnlp lint` names the sizes an element has when a size class is missing (`framework_classes_exist`), such as `title--small` to `title--xxlarge` for `title--mega`, and links to the Framework's Element Sizes page. Each element has its own set of sizes.
- The `hn-stories` example uses `title--small` in its half views. It had `title--xsmall`, which no Framework release has, so those titles rendered at the default size.
- `trmnlp lint` reports a Framework class behind screen prefixes that its release does not define for it (`framework_prefixes_exist`): a prefix that does not exist, such as `xl:value--large`, prefixes out of order, such as `portrait:lg:value--large`, or a prefix the class has no variant for, such as `dark:value--large`. TRMNL ignores the class and says nothing. The lists come from each release's `plugins.css`; `rake framework:classes` refreshes them.
- `trmnlp lint` reports a plain `https://` link in a custom field's description (`custom_field_links_embedded`), as TRMNL's recipe review does. An embedded `<a>` link is shorter, opens in a new tab and is plainly clickable; a link written without `https://` stays an unlinked example.
- `trmnlp lint` reports a `settings.yml`, view or transform over 100 KB (`files_under_upload_limit`). TRMNL refuses to import such a file, so `trmnlp push` failed, even when a transform trims the data and the plugin renders in `serve`. Thanks to @barrymichaeldoyle for #252.

## 0.25.0

- `trmnlp lint` also reports a `content--` class that the plugin's Framework release does not have (`framework_classes_exist`), such as `content--xsmall`. Rich Text sizes stop at `content--small`, and a missing one leaves the text at the default size.

## 0.24.0

- `it_behaves_like 'a publishable recipe'` names a screen's palette and dark mode in its examples, so a group that draws the TRMNL X in color and in 1-bit, or in light and dark, can tell them apart.
- `trmnlp test --report` writes `og-vs-x.png`: the full view on TRMNL OG and TRMNL X side by side at the same height, first on the report page and as `og_vs_x` in `report.json`. It shows a recipe whose content is small on the X with a lot of empty space.
- `trmnlp lint` reports a `select` form field with only Yes and No options (`yes_no_selects_are_boolean`), which should be a `boolean` switch, and separate latitude and longitude fields (`coordinates_use_lat_lon`), which should be one `lat_lon` field.
- `trmnlp lint` reports a plugin whose `author_bio` custom field gives no email address, web link or GitHub link. TRMNL's recipe review asks for one, and a Discord link alone is not enough.
- `trmnlp lint` reports a `title_bar` inside a `layout` (`title_bar_outside_layout`), a `layout` inside another `layout` (`no_nested_layouts`), and a `value--`, `label--`, `title--`, `description--` or `text--` class that the plugin's Framework release does not have (`framework_classes_exist`), such as `value--medium`. TRMNL renders all three wrong or not at all and says nothing. The class lists come from each release's `plugins.css`; `rake framework:classes` refreshes them.
- `trmnlp lint` reports a QR code image loaded from an external service, such as api.qrserver.com or quickchart.io/qr, in an `<img>` src or a CSS `url()` (`no_external_qr_codes`). TRMNL asks recipes to use the built-in `qr_code` Liquid filter.

## 0.23.1

- A transform that prints more than about 64 KB no longer hangs until its timeout in `trmnlp test` and `trmnlp serve`; its output is read while it runs.

## 0.23.0

- `TRMNLP::Poller#fetch_responses` is public: each polling url as TRMNL resolves it, with its live response. A tool can keep them as the mocks `trmnlp test` answers with.
- `it_behaves_like 'a publishable recipe'` uses the group's `data`, so a webhook plugin's examples can draw from the merge variables it stores.
- A static plugin with blank `static_data` renders with no data, as on TRMNL, instead of failing with "invalid JSON in static_data". A byte order mark before the JSON is skipped, as on TRMNL.

## 0.22.1

- The Docker image runs liquid 5.14 and selenium-webdriver 4.50, as TRMNL does. It had 5.13 and 4.48, so Liquid output could differ from TRMNL. Installs of the gem already took the newer versions.

## 0.22.0

- The `bin/trmnlp` script that `trmnlp init` writes takes the steps that run the Docker image from the image, once a day, so a fix to them reaches every plugin with the image. Before, each plugin kept its own copy, which changed only when `trmnlp init` ran again. A plugin made before this release gets the new script from `trmnlp init <its folder>`, answering `y` for `bin/trmnlp` only, once.

## 0.21.0

- The `bin/trmnlp` script that `trmnlp init` writes pulls a newer `trmnl/trmnlp` image once a day, so a Docker user stays on the latest release. Before, it ran whatever image was pulled first. The README shows how to install the script as `trmnlp` with Docker alone.
- The `bin/trmnlp` script that `trmnlp init` writes runs every command in Docker as the gem would. It asked for a terminal it did not have on CI and in scripts (`the input device is not a TTY`), and published port 4567 for every command, so `lint` and `test` failed while `serve` ran and `serve --port` could not be reached. On Linux it runs as you, so snapshots and `_build` are not root's. A plugin's OAuth tokens and saved data are kept between runs, and `CI` and `TRMNL_API_KEY` reach trmnlp. Saved as `trmnlp` on the `PATH`, it no longer starts itself without end. An existing plugin gets the new script from `trmnlp init <its folder>`, answering `y` for `bin/trmnlp` only.
- The README asks for Ruby >= 4.0 to install the gem, as the gem does. It said 3.4.
- `trmnlp lint` reports a filter that neither Liquid nor trmnl-liquid defines (`no_unknown_filters`), such as a typo or a LiquidJS filter like `push`. TRMNL outputs the value unfiltered, and `serve` and `build` drew it the same way, so nothing showed the mistake.
- The Docker image includes geckodriver, so it draws screens on arm64 Linux such as a Raspberry Pi. Selenium downloaded it on every run that draws a screen (`test`, `build`, `serve`), which took about half a second and failed with no network, and on arm64 without x86 emulation it could not download one at all (`Unable to obtain geckodriver`).
- Every command checks RubyGems for a newer stable release, once a day, and suggests a Gem or Bundler update command on stderr; `trmnlp version` always asks. `--quiet` or `TRMNLP_NO_UPDATE_NOTIFIER=1` skips it, and network failures leave output and exit status unchanged.
- `have_no_overflow(except: '.forecast')` and `screen.overflowing(except:)` leave out a box that hides content on purpose, and everything inside it.

## 0.20.0

- `trmnlp lint` skips the rules listed under `ignored_lint_rules` in `.trmnlp.yml`, in text and JSON output alike. An unknown rule ID is an error that lists the known ones.
- `trmnlp lint`, `build` and `serve` accept the `hidden` field type, which TRMNL renders as a hidden input. They warned "unknown field_type: hidden".
- The README lists `trmnlp test` under Commands, and the guide to testing plugins moved to `docs/testing.md`, with how to share setup through `tests/spec_helper.rb`.
- `trmnlp test`: `have_qr_code` on an element wholly off the left or top of the screen finds no code. It scanned part of the screen instead, because ImageMagick reads a crop 0 pixels wide as the whole width.
- `it_behaves_like 'a publishable recipe'` no longer checks overflow. `have_no_overflow` flags text cut short on purpose (`text-overflow: ellipsis`, `-webkit-line-clamp`) on most list and calendar recipes, so authors filtered it out; the matcher stays for examples that call it.
- `have_no_overflow` passes text cut short on purpose (`text-overflow: ellipsis`, `-webkit-line-clamp`) and text whose font is taller than its line, when only the empty space below it is cut. It reports a box only when a child box or a glyph's ink crosses its edge, so cut descenders still fail, and it now reports a scrolling box (`overflow: auto` or `scroll`) whose content is cut.
- `have_no_problems` ignores Firefox's "ResizeObserver loop completed with undelivered notifications", which it raises when a ResizeObserver resizes what it observes, as FullCalendar does. Browsers report it as a page error, but nothing is broken.
- `it_behaves_like 'a publishable recipe'` also uses the group's `variables` (for Plugin Merge recipes) and `now` when the group defines them. It passed only `mocks` and `custom_fields`, so such a recipe was drawn without its variables and on the real clock.
- `trmnlp test`: under `now:`, the page's clock starts at `now:` when the page runs. It started seconds late, by however long Firefox took to load the page. `Date()` without `new` no longer throws, and `Intl.DateTimeFormat#format` and `#formatToParts` given no date use `now:`.
- `trmnlp test --report` writes a report per process under parallel_tests (`report`, `report2`, ...) instead of each process overwriting the last. The README shows how to run a plugin's tests in parallel.
- `serve`, `build` and `test` skip resizing the page when it is already the size asked for, and check a resize every 0.01 s instead of 0.1 s. About 0.04 s faster a render.
- The bundled list of Framework versions goes up to 3.4.0, so offline, `trmnlp build` and `serve` no longer warn that a plugin pinned to 3.3.0 or later is not a published version. A release refreshes the list before it builds the gem.
- The `qr_code` filter draws a white border four modules wide inside the code's box, so it scans in dark mode and on a dark page. The box keeps its size and the modules shrink to make room.
- `trmnlp test`: `data:` reaches a static plugin. It was ignored there, so the test rendered the `static_data` in `settings.yml`.
- `trmnlp test` takes a screen's PNG only when a test asks for it (`match_snapshot`, `fit_image_size_limit`, `png_path`, `--report`). A test that only reads the page no longer waits for the screenshot and its quantizing, about 0.15 seconds a render. The picture is of the page when it is first asked for, so a page changed with `evaluate` before `match_snapshot` is drawn changed.
- `trmnlp test` opens each page from a local address instead of writing it into `about:blank` with its stylesheets inlined, so Firefox parses the Framework's 15 MB stylesheet once for the run: 10 renders take 5.5 seconds where they took 10.1, and trmnlp's own suite 89 seconds where it took 114. The page still gets no storage, cookies or `Referer`, as on TRMNL. Its `location` and the `Origin` of its cross-origin requests are `http://127.0.0.1:<port>`, and a relative URL is not found. (#193)
- Every screenshot is 0.1 to 0.2 s faster, in `test`, `build` and `serve`. Stopping the page's timers before the capture cleared 100,000 timer ids one by one; it now clears only the ids the page has used.
- A font file that never arrives no longer hangs a render until WebDriver's 30 second limit (`Selenium::WebDriver::Error::ScriptTimeoutError: Timed out after 30000 ms`), in `test`, `build` and `serve`. The page is given 10 seconds for its fonts, loaded once more, and then fails with the names of the fonts still loading.
- `have_qr_code` checks that a QR code scans in a screen's PNG, and with a String or Regexp what it reads; `within:` scans one element and `screen.qr_codes` lists every text. It uses zbar, which the Docker image now includes.

## 0.19.0

- `it_behaves_like 'a publishable recipe'` also checks every screen for leaked values (`undefined`, `NaN`, `null`, `[object Object]`, `Liquid error`, raw `{{` or `{%`), draws the full view when the API answers with nothing, answers 500 or cannot be reached, and draws it with each option of every select field. New matchers: `have_no_leaked_text` and `have_no_transform_error`. (#181)

## 0.18.1

- Pages narrower than a Firefox window render, such as a 480x800 TRMNL OG in portrait, in `serve`, `build` and `test`. trmnlp sets the page's viewport with WebDriver BiDi, as TRMNL does, instead of resizing the window, which Firefox will not size under about 500px. (#178)
- `it_behaves_like 'a publishable recipe'` also draws every view on the TRMNL OG (2-bit) in portrait. (#179)

## 0.18.0

- `it_behaves_like 'a publishable recipe'` checks what a recipe should hold before it is published: every view draws without overflow or page errors on the TRMNL OG (1-bit and 2-bit) and the TRMNL X (landscape and portrait), and the transform runs without error within TRMNL's limits. `trmnlp init`'s starter spec uses it. (#176)

## 0.17.2

- `trmnlp test` no longer inlines a stylesheet link inside a script's string, such as a CDN fallback written with `document.write`. It broke the script, and every render came out blank. (#174)

## 0.17.1

- `trmnlp test --report` writes its images readable by everyone, and `--update` its snapshots. They kept the 0600 mode of the screen's temp file, so under the `trmnl/trmnlp` image, which runs as root, the init workflow could not upload the report. (#171)
- Capybara's matchers compose with `.and` and `.or` in a plugin's tests. (#172)

## 0.17.0

- `trmnlp init` adds a starter `tests/plugin_spec.rb`, and its GitHub workflow gains a `test` job: `trmnlp test --report` in the `trmnl/trmnlp` image (one `TRMNLP_IMAGE` setting picks the tag), the report uploaded, a manual `update_snapshots` run, and the push to TRMNL waiting for lint and tests. (#168)
- `trmnlp test --report DIR` writes a report of the run: every example with each screen it rendered (the PNG, an outline of every drawn box, the page's problems) and each transform it ran (time, memory, requests), as `DIR/index.html` and `DIR/report.json`. Under GitHub Actions it adds the counts and the failures to the run's summary. (#167)
- A polling plugin with no polling url runs its transform on empty data, as TRMNL does, instead of warning "config must specify polling_url" and counting it as a failed fetch, which stopped the transform's state being saved. A plugin whose transform fetches everything itself has no polling url. (#166)
- `trmnlp test` runs a plugin's RSpec files in `tests/` through trmnlp's own pipeline: `trmnl.transform` and `trmnl.render` with fake APIs (the transform's own HTTPS requests included, in any language), a fixed clock (libfaketime, macOS and Linux), saved state, any TRMNL device, Capybara's matchers on what Firefox drew, layout boxes, overflow checks and PNG snapshots. See the README's Testing Plugins section. (#165)
- A responsive `qr_code` keeps its own size, as on TRMNL. The hosted service gives the SVG a width, a height and `max-width:100%;height:auto` (core's `trmnl_liquid_qr_code_intrinsic_size` initializer), and trmnlp now does the same. Without it, a code in a shrink-to-fit container such as a `flex flex--col` column shrank to the width of its neighbors, or to nothing. (#162)
- The Framework script loads as a module, as on TRMNL. A module runs after the page is parsed, so a plugin script that calls the Framework straight away now fails locally the way it fails on the device, instead of only on the device. (#163)
- A transform's `trmnl_state` is not saved when the poll before it failed, as on TRMNL: a state built from an error or an empty response would replace the last good one. The key is still kept out of the rendered data. (#163)

## 0.16.0

- Webhook posts must wrap their data in `merge_variables`, as TRMNL requires, and `merge_strategy` (`replace`, `deep_merge`, or `stream` with `stream_limit`) works from the body or the query string. A post without the wrapper is refused with TRMNL's message and a 422; a body that is not JSON gets a 400. Before, trmnlp stored the raw body and always answered 200, so a correct post rendered its data under `merge_variables.*`. A post over 5 kB is stored with a warning, since trmnlp cannot know your plan's limit. (#155)
- Polled and posted data is cached per project, so two plugins no longer share one `data.json`. Data cached by an older trmnlp is not read: a polling plugin polls again on start, and a webhook plugin needs one new post. (#155)
- A webhook plugin with a transform runs it once, when a post arrives, and stores the result, as TRMNL does; renders no longer run it. A transform's `trmnl_state` comes back as `trmnl.state` on its next run and in the markup, and `trmnl.previous_merge_variables` carries what the last run stored. (#155)
- `trmnl.plugin_settings` carries the plugin's name as `instance_name`, plus `no_screen_padding` and `data_fetched_utc`; `polling_url` appears only for a polling plugin and is the unrendered url; `polling_headers` is gone. `trmnl.device` carries `orientation` from the picker. The `trmnl` namespace now wins over a `trmnl` key in fetched data, as on TRMNL. (#155, #158)
- `dark_mode: 'yes'` darkens every render, `trmnlp build` and PNGs included, and a dark render gets the bare `dark-mode` class Framework 1.x inverts on. The default font class is `screen--fonts-trmnl`, the picker's `screen--1x` is dropped, and a theme select adds `screen--theme-*` with the theme's stylesheet on Framework 3.2.0 and later. `window.I18n.andXMore` uses the user's locale. (#155)
- A select custom field saves what TRMNL saves: "New York" as `new_york`, a `{ Label: value }` option as its value. The editor saved the label, so `{% if units == "metric" %}` matched only on TRMNL. A label already in `.trmnlp.yml` is read as its value. (#158)
- A custom field's `default` fills a blank value, in the markup and in the polling url, headers and body, and a custom field set to `{{ env.X }}` in `.trmnlp.yml` reaches the markup filled in, as it already did for polling. Polling is skipped with TRMNL's "Plugin is not configured" message while a field the url needs is blank. (#158)
- Polling follows TRMNL: the url, headers and body render with the `trmnl` namespace; urls split on CR or LF and drop blank lines; a GET sends the polling body as its query string; up to 5 redirects are followed, dropping `Authorization` when the host changes; reads time out after 10 s with one retry; a 429 or 5xx is a failed fetch while a 4xx body still renders; CSV, markdown, a byte order mark and an unlisted content type parse as on TRMNL. A url that resolves to a private address gets a warning, since TRMNL refuses it, but is still fetched. Logs and warnings leave out the query string, which often holds an api key. (#158)
- Merge variables over 100 kB fail the render with TRMNL's message. A transform stops after 5 s, gets `trmnl.oauth` when an account is connected, keeps the last good output when it fails, and renders nothing from an output that is not an object. (#158)
- `l_word`, `l_date`, `pluralize` and `number_to_currency` render as on TRMNL in its 29 locales: `pluralize` gave "3 persons", `number_to_currency: "de"` gave `de1,234.50`, and any non-English `l_word` or `l_date` raised. The locale data is copied from trmnl-i18n and rails-i18n into `db/data/locales` by `rake i18n:sync`, so trmnlp needs no Rails gems. (#156)
- PNG renders follow TRMNL's renderer: a page dithers only when it asks for it with `image-dither`, otherwise it is posterized with TRMNL's ImageMagick steps, and the capture waits for the Framework's ready signals (up to 5 s, 12 s with a map). Highcharts charts rendered blank, since the unversioned CDN url refuses a page with no Referer; they now load TRMNL's 12.3.0 copy. Text is no longer drawn with antialiasing turned off, which brings it closer to TRMNL's own PNGs. (#157)
- The `async_polling` strategy works locally: `{{ callback_url }}` points at the preview server, and the callback answers as TRMNL does, 410 for a stale or expired request. The `plugin_merge` strategy works too: list each referenced plugin as `<keyname>_<id>: <path to its trmnlp project>` under `merged_plugins` in `.trmnlp.yml`, and the markup gets TRMNL's merged data. (#160)
- `trmnlp lint` reports a filter that only `custom_filters` in `.trmnlp.yml` defines (`no_custom_filters`). TRMNL does not load those modules and outputs the value unfiltered. (#159)

## 0.15.0

- `trmnlp lint` names where each finding is: a rule ID such as `[no_opacity]`, then the file, line and column with the source line. Before, it printed only the message, so you had to search every view and Shared for the cause. `trmnlp lint --format json` writes the same report as one JSON object (`version`, `passed`, `issues`) for CI. Exit statuses are unchanged, and the values of unused custom fields in `.trmnlp.yml` are never printed. (#153)
- The inline-style check counts real CSS declarations in `style` attributes, still with a limit of six. It counted eight property names anywhere in the markup, so `font-size` in an HTML comment or a `<style>` block failed while seven `style="color:red"` passed. Comments, scripts, text and `<style>` blocks no longer count, and declarations inside Liquid `{% if %}` branches all count. (#152)

## 0.14.2

- A failed transform prints its stderr once. The `transform failed:` line repeated the whole stack trace that the `transform stderr:` line had just printed; it now names only the exit code. The preview page still shows the full error. (#148)
- When a polling URL answers 401 and an OAuth account is connected, trmnlp refreshes the token and polls once more, as the hosted service does. Before, it refreshed only once the stored expiry had passed, so a token the provider revoked early kept failing until you reconnected. (#150)
- A polling response that is not a 200 still reaches the markup and the transform, as on the hosted service, with a warning for a status outside 2xx. trmnlp replaced it with `{}`, so a transform that follows a 202 "pending job" body (`job_id`, `poll`) got nothing locally. (#146)
- `trmnlp lint` reports bracketed Framework classes the Framework never generates, such as `w--[192px]` (sizes stop at 128px), `gap--[60px]` and `rounded--[51px]` (both stop at 50px), `h--[6cqw]` (height takes `cqh`) and, from 3.2.0, a screen-prefixed `md:gap--[20px]`. They match no CSS rule, so they do nothing: a flag sized `lg:w--[192px]` stayed at its smaller width on the X with no warning. The ranges are checked against every 3.x `plugins.css`, and plugins on Framework 2 or earlier are skipped, since v2 generated wider sizes. (#149)

## 0.14.1

- `trmnlp lint` reports a `recipe_overview` under 100 words. Below that, TRMNL serves the public recipe page with `robots: noindex`, so the recipe never appears in Google or other search engines, and nothing said so: the page looked fine, and only its HTML gave it away. A blank overview still passes, since private plugins have none. (#144)

## 0.14.0

- `trmnlp serve` and `build` print what the transform writes to stdout and stderr (`console.log`, `print`, `puts`), one `transform stdout:` / `transform stderr:` line each, so a transform can be debugged without returning its logs in the data. (#128)
- The OAuth token exchange and refresh honor `oauth_token_request_auth_method` the way the hosted service does: HTTP Basic only for `header`, otherwise the client credentials go in the request body. trmnlp used HTTP Basic whenever a client secret was set, so a provider that wants the credentials in the body rejected the callback with `invalid_client: client_id is required`. A plugin that relied on HTTP Basic locally sets `oauth_token_request_auth_method: header`, which the hosted service already needs. (#121)
- `polling_headers` are parsed the way the hosted service parses them: one header per line, `Name: Value` as well as `Name=Value`, a JSON object, and values that contain `=`. Before, trmnlp split only on `&`, so headers saved one per line made the whole poll fail with "cannot include CR/LF" and the markup and transform got no polled data (no `IDX_0`/`IDX_1`). (#127)
- `trmnlp lint` no longer reports a custom field as unused when only the serverless transform (`src/transform.{py,rb,php,js}`) reads it. Plugins that move their data handling into the transform, reading fields from `input["trmnl"]["plugin_settings"]["custom_fields_values"]`, got one "is not used in form fields or markup" warning per field. The check now searches the transform as well, and its message names it. (#136)

## 0.13.2

- `google_photos_picker`, `json`, `modal_trigger` and `oauth_provider_select` are known form field types, so `trmnlp lint`, `build` and `serve` no longer warn "unknown field_type" for them. The hosted service renders all four. (#137)
- The README documents `recipe_overview:` in `src/settings.yml`, the recipe page text that `trmnlp push` and `pull` already carry. (#138)

## 0.13.1

- `lat_lon` is a known form field type, so `trmnlp lint`, `build` and `serve` no longer warn "unknown field_type: lat_lon" for a location field. The vendored list in `db/data/form_fields.yml` predated the hosted service adding it. (#129)

## 0.13.0

- `trmnlp login` now accepts the scoped API keys trmnl.com issues with a `trmnl_` prefix, as well as `user_` account keys. It used to refuse them with "Invalid API key; did you copy it from the right place?" before checking them with the server. A scoped key needs the profile capability to log in, read to list and pull, and content to push. With delete as well, a failed first push removes the plugin it created. (#132)
- The local preview now fills the `trmnl` fields the hosted service added: `trmnl.device.model`, `bit_depth`, `firmware_version`, `refresh_interval_seconds`, `sleep_mode_enabled`, `sleep_start_time` and `sleep_end_time`, and `trmnl.plugin_settings.refresh_interval_minutes`. The model and bit depth follow the device picker, with `og_plus` and 2 when nothing is picked. (#131)

## 0.12.0

- `required_ruby_version` is now `>= 4.0`, matching the Ruby version trmnlp actually needs. It has understated the real floor since 0.4.0: both `xdg` (Ruby 4.0 in the 10.x series pinned since 0.8.0) and `trmnl-liquid` (Ruby 4.0 since 0.5.0) require more than the gemspec claimed. RubyGems resolves against the declared value, so `gem install trmnl_preview` on an older Ruby did not fail. It quietly walked backwards to the newest version whose dependency tree resolved, reporting "Successfully installed" for a build up to twenty months old. On Ruby 3.4 that was 0.7.1, and on Ruby 3.3 and below it was 0.3.2, which predates the Thor CLI and offers only `serve`, `build` and `version`. Asking for the current version explicitly (`gem install trmnl_preview -v 0.11.0`) crashed RubyGems inside its own conflict reporting rather than explaining the problem. Installing on an unsupported Ruby now stops with "requires Ruby version >= 4.0".
- Dependencies updated to their current releases. `trmnl-liquid` moves from 0.7.0 to 0.8.2, the only pin that excluded a newer release; every other dependency already resolved to its newest version on a fresh install. The two trmnl-liquid versions ship identical code and identical dependencies, so rendering is unchanged.

## 0.11.0

- `framework_version:` now resolves against the release manifest published by the design system, not only the version list shipped inside the gem, so a framework version released after your trmnlp install can be pinned without upgrading. The manifest is read once per run with a 2 second timeout. If the request fails, or the response is not a version list, the copy bundled in the gem is used and rendering continues. That bundled copy is refreshed here too: `latest` moves from 3.1.1 to 3.2.0.
- `rake framework:sync` reads the published manifest by default. Pass a local design-system checkout (`rake framework:sync[/path/to/repo]`) for the previous behaviour.

## 0.10.0

- Added support for the `description` plugin setting, an optional one-line summary of the plugin. `trmnlp init` scaffolds the key in `src/settings.yml`, `trmnlp lint` reports descriptions longer than 35 characters (the hosted service's limit), and `trmnlp list` shows a DESCRIPTION column when any plugin has one. Only the length is checked. Storing the value needs the matching hosted service release; until then `trmnlp push` drops it, because it rewrites the local `settings.yml` from the server's response.
- `trmnlp push` now offers to delete the server-side transform script when the project has no local `transform.*` file. Previously, deleting the file locally was a silent no-op: the server kept executing its copy and every `trmnlp pull` re-created the file. Answering yes sends `serverless_language: none` in the pushed settings.yml, which the server consumes as an explicit removal request. `--force` pushes skip the question and behave exactly as before; a failed server check never blocks the push.

## 0.9.0

- Added OAuth2 support for local plugin preview (beta). Configure a provider with the flat `oauth_*` keys in `src/settings.yml` (authorize and token URLs, scopes, optional PKCE), which round-trip through `trmnlp push` and `pull`. Set `TRMNL_OAUTH_CLIENT_ID` and `TRMNL_OAUTH_CLIENT_SECRET` in your environment (credentials stay local and are never synced), and register `http://localhost:4567/oauth/callback` as the redirect URI in your OAuth app. `trmnlp serve` shows a Connect banner that runs the authorization code flow in the browser, stores the tokens in the cache directory (never in the project), and refreshes them before they expire. The access token is exposed to polling templates as `{{ oauth_access_token }}`, matching the hosted service. This is a beta feature; please report incorrect behaviour at https://github.com/usetrmnl/trmnlp/issues.

## 0.8.10

- Fixed Python serverless transforms failing on Windows. The local subprocess backend hardcoded `python3`, which the python.org Windows installer does not put on PATH (it installs `python` and the `py` launcher), so every Python transform raised "interpreter not available". The interpreter is now resolved from a per-language list of command candidates (`python3`, then `python`, then the `py` launcher) using a cross-platform PATH lookup, leaving POSIX behavior unchanged. (#116)

## 0.8.9

- Fixed `trmnlp serve` binding to localhost under Podman, which left the dev server unreachable through published ports. Container detection only looked for `/.dockerenv`, which Docker writes but Podman does not, so `serve` fell back to `127.0.0.1`. It now also checks for `/run/.containerenv`, which Podman writes, so the automatic `0.0.0.0` bind works for both runtimes. (#112)

## 0.8.8

- Added a `--server` flag to `trmnlp login` so commands like `trmnlp push` can target a self-hosted (BYOS) server. The chosen URL is saved as `base_url`, and the `user_` API key prefix is only required for trmnl.com; BYOS servers accept their own token formats. A scheme-less `--server` value (such as `localhost:3000`) no longer crashes the host check. (#113)
- `trmnlp list` now shows plugins with a nil `plugin_id`, which BYOS servers like LaraPaper return. (#113)

## 0.8.7

- Fixed `.trmnlp.yml` `variables` overrides under the `trmnl` namespace being dropped. The assembler re-applied the pre-override namespace after the transform, clobbering user overrides like `trmnl.user.time_zone`. (#110)
- Fixed the transform receiving the `trmnl.system` namespace, which the hosted service withholds. Transforms now see only `trmnl.user`, `trmnl.device`, and `trmnl.plugin_settings`, matching production.
- Added `trmnl.user.id` to the user namespace so its shape matches the hosted service.

## 0.8.6

- Fix missing form fields `db/data/form_fields.yml`.

## 0.8.5

- Fixed `pluralize`, `number_with_delimiter`, and `number_to_currency` Liquid filters raising `Liquid error: internal`. `trmnl-liquid` 0.7 moved `RailsHelpers` behind an opt-in `load(:rails)`, but the filters still probed `RailsHelpers.respond_to?` against the now-undefined constant. Stubbing an empty module makes the probe return false so the bundled fallback implementations run. (#105)

## 0.8.4

- Fixed `trmnlp serve` hanging after switching between browser tabs. Live reload now uses `rack.hijack` so SSE connections release their Puma worker thread immediately instead of holding it for the lifetime of the tab.
- Fixed Ctrl-C requiring three presses to stop the dev server. filewatcher 3.0.1 was clobbering Puma's signal handlers with its own `trap('INT') { exit }`.
- Fixed scaffolded plugins silently skipping their transform when `settings.yml` had `serverless_language: ''`. The empty string was treated as truthy in Ruby and short-circuited the file-extension fallback.
- Docker examples in the README now use `--pull always` (and `pull_policy: always` for Compose) so a new release is picked up on the next `docker run` without a manual pull.

## 0.8.3

- `trmnlp init` and `trmnlp clone` now scaffold a `.github/workflows/trmnl.yml` CI workflow and a `.gitignore`, and run `git init -b main`, so a cloned plugin is ready to push to GitHub and deploy on every commit to `main`
- Added `--skip-git` to `trmnlp init` and `trmnlp clone` for projects that manage Git themselves
- The Docker image now ships `git` so the `docker run trmnl/trmnlp clone` flow leaves a ready-to-push project on the host
- View templates now ship canonical `layout` + `title_bar` markup that passes `trmnlp lint`

## 0.8.2

- Fixed `framework_version: latest` rendering against the auto-upgrading `/latest/` asset path instead of the current concrete release, matching the hosted service (#99)
- Cleanup and minor improvements

## 0.8.1

### Added

- `trmnlp build --png` renders a PNG for every view alongside the HTML, with `--width`, `--height`, and `--color-depth` flags to override the defaults (#92)
- Colour-coded the preview's payload-size badge — yellow from 75 KB, red from 100 KB — so an oversized merge-variable payload is visible at a glance (#67)
- Added colour to CLI output — `lint` results, warnings, and errors — suppressed automatically when output is piped or redirected (#33)

### Fixed

- `trmnlp init` no longer produces read-only project files when trmnlp itself is installed read-only, such as on NixOS (#83)
- Non-JSON polling responses (`text/html`, `text/plain`) are exposed to templates as `{{ data }}`, matching the hosted service — previously `{{ text }}` (#81)

### Housekeeping

- Added SimpleCov coverage tracking, gated in CI at a 90% floor, plus dedicated specs for every lint check
- Extracted the headless-Firefox driver into a shared `FirefoxDriver` module used by both `serve` and `build --png`

## 0.8.0

### Housekeeping

- Upgraded the development, CI, and Docker baseline to Ruby 4.0.4
- Replaced the faye-websocket live reload with server-sent events, removing the eventmachine dependency
- Upgraded `filewatcher` to 3.x for Ruby 4.0 support
- Upgraded `mini_magick` to 5.x (ImageMagick 7 only)
- Upgraded `rubyzip` to 3.x
- Upgraded `puma` to 8.x
- Upgraded `oj` and `selenium-webdriver` to their latest releases
- Upgraded `trmnl-liquid` to 0.7 and `xdg` to 10
- Added the `cgi` gem, removed from Ruby's standard library in 4.0
- Dropped the redundant `pathname` gem dependency; Ruby provides `Pathname` built in
- Added `.rspec` configuration and a `Rakefile`

### Refactor

- Refactored screen generation into focused objects: `Screen`, `Screenshot`, `Renderer`, `ImageQuantizer`, `BrowserPool`, `Reporter`, `Watcher`, `Poller`, `UserDataAssembler`
- Added support for `text/html` and `text/plain` polling responses with JSON body sniffing (#81)
- Fixed Liquid conditionals (`{% if %}...{% endif %}`) spanning `polling_headers` values (#79)
- Fixed multi-select custom_fields being coerced into JSON strings — arrays now preserved (#80)
- Fixed `trmnl.device.{width,height}` in user-data so they reflect the picker's selected model (#94)
- Fixed `Permission denied` from `trmnlp clone` on Linux when overwriting template files (#83)
- Fixed deprecated `convert` warning by switching to mini_magick's `Magick` tool (#89)

### Serverless Transforms

- Added `transform_runtime:` config in `.trmnlp.yml` — serverless transforms are enabled by default and run whenever a `src/transform.*` file is present; set to `disabled` to turn them off
- Added `serverless_daemon_url:` override for pointing at a remote transform daemon (production-fidelity testing, shared team daemons)
- Added `serverless_language:` override (`python`, `ruby`, `php`, `node`)
- Added detection of `src/transform.{py,rb,php,js}` with language inferred from extension
- Added `TRMNLP::TransformClient` strategy host that selects `TransformBackend::Subprocess` (default) or `TransformBackend::Http` (when `serverless_daemon_url` is set) via `.from_config`
- Added `TRMNLP::TransformBackend::Subprocess` — local subprocess execution mirroring the hosted serverless wrapper contract verbatim, output flows back via a per-execution tempfile
- Added `python3`, `nodejs`, and `php-cli` to the main `Dockerfile`'s runtime stage alongside the existing `ruby` so all four supported transform languages work out of the box — no sidecar required
- Added transform-error surfacing in the preview UI when execution fails
- Added filewatcher re-poll when transform source changes (hot reload)
- Added `examples/hn-stories/` — a complete worked example fetching Hacker News top stories and rendering across all four sizes

### Framework Picker

- Added `framework_version:` plugin setting in `src/settings.yml` (defaults to `latest`, supports pinning to any released version) — round-trips through `trmnlp push`/`pull` alongside the hosted plugin archive format
- Added `framework_asset_host:` override in `.trmnlp.yml` for offline / mirrored development
- Added `TRMNLP::FrameworkVersion` mirroring the hosted framework versioning
- Added `rake framework:sync` to refresh `db/data/framework_versions.yml` from a local design-system checkout
- Updated `render_html.erb` to derive CSS/JS URLs from the resolved framework version

### FormField & Init Template

- Added FormField schema vendored from the hosted service (`db/data/form_fields.yml`) covering the full field-type allowlist
- Refreshed the `trmnlp init` template to scaffold `framework_version` and transform configuration, including a `transform.py.example`
- Fixed non-portable `/bin/bash` shebang in the generated `bin/trmnlp` (#78)

## 0.7.0

- Switch from Puppeteer + CDP to Selenium + WebDriver BiDi (@SorceressLyra)

## 0.6.1

- Update trmnl-liquid to 0.4.0

## 0.6.0

- Drop trmnl-component in lieu of plain iframe
- Add [trmnl-picker](https://github.com/usetrmnl/trmnl-picker) to support new TRMNL and BYOD screens
- Fix mashup layout previews

## 0.5.10

- Fix interpolation of multi-line polling URLs with custom fields

## 0.5.9

- Add `pathname` dependency

## 0.5.8

- Improve Docker commands in `bin/trmnlp` (@jrand0m, @jbarreiros)

## 0.5.7

- Use the `trmnl-liquid` gem so tags and filters stay up-to-date with the hosted offering

## 0.5.6

- Fixed bug that left blank plugins on server after upload failed
- Fixed bug creating upload.zip after previous upload had failed
- Added support to read API key fromk `TRMNL_API_KEY` environment variable (@andi4000)
- Fixed `init` command in Docker container (@jbarreiros)
- Automatically remove ephemeral Docker container after exit (@andi4000)

## 0.5.5

- Added dark mode (@stephenyeargin)
- Added override for `polling_url` in project config (@heroheman)
- Reworked `bin/dev` into more generic `bin/trmnlp`
- Fixed pull, push, and clone commands on Windows (@eugenio)

## 0.5.4

- Added `shared.liquid` file to template (@mariovisic)
- Stringified custom field values to match production (@mariovisic)
- Optimized image generation (@sd416)
- Fixed preview from growing when JSON data becomes too wide (@stephenyeargin)

## 0.5.3

- Added support for [reusable markup](https://docs.trmnl.com/go/reusing-markup) in `shared.liquid`
- Replaced custom case images with [\<trmnl-frame\> component](https://github.com/usetrmnl/trmnl-component)
- Updated custom Liquid filters
- Added API key validation during `trmnlp login`

## 0.5.2

- Added `time_zone` project config option, which is injected into `trmnl.user` variables
- Fixed time zone to always be UTC, matching trmnl.com servers (#38)

## 0.5.1

- Fixed `trmnl init`

## 0.5.0

- Added `trmlnp init` command
- Added `trmnlp clone` command
- Improved `trmnlp push` to create remote plugin on first publish
- Changed syntax of `trmnlp push` and `trmnlp pull` commands
- Added `oj` gem for JSON parsing (#32)

## 0.4.0

### Plugin Migration Strategy

The plugin directory structure has changed to better align with the [plugin archive format](https://help.trmnl.com/en/articles/10542599-importing-and-exporting-private-plugins#h_581fb988f0). 

Here is a migration strategy for existing plugin repositories:

1. Create `.trmnlp.yml` and bring over preview settings from `config.toml` - [see README](README.md)
2. Rename directory `views/` to `src/`
3. Create `src/settings.yml` and bring over plugin settings from `config.toml` - [see TRMNL docs](https://help.trmnl.com/en/articles/10542599-importing-and-exporting-private-plugins#h_581fb988f0)
4. Delete `config.toml`

### Changes

- Change plugin directory structure (see README for details)
- Add `login`, `push`, and `pull` commands
- Bring up-to-date with latest private plugin features:
  - Add `static` strategy
  - Add polling features: multiple URLs, new verbs, and request body
  - Add settings `dark_mode`, `no_screen_padding`, `custom_fields`
  - Add interpolation of custom fields in `polling\_\*` options
  - Add `{{ trmnl }}` variables 
- Add `watch` config
- Add interpolation of environment variables in `.trmnlp.yml` via `{{ env }}`
- Add auto-reload when `.trmnlp.yml` or `settings.yml` changes
- Add variable display
- Fix crash when #poll_data fails (#12)
- Fix git runtime error in Docker container (#12)



## 0.3.2

- Add bitmap rendering
- Add TRMNL's [custom plugin filters](https://help.trmnl.com/en/articles/10347358-custom-plugin-filters)
- Add support for user-supplied custom filters

## 0.3.1

- Add live render

## 0.3.0

- Add poll button
- Add case image overlays
- Add `trmnlp build` command
- Add support for `url` pointing to a local JSON data file

## 0.2.0

- Add "commands" concept to `trmnlp` executable
- `trmnlp serve` improvements
  - Add argument for plugin directory
  - Add options `-b` and `-p` for host bind and port, respectively
- Add Dockerfile

## 0.1.2

- Initial working release
