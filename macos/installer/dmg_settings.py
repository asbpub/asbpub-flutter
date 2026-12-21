# dmgbuild configuration for AsbPub macOS HiDPI Retina DMG.
# Passed via: dmgbuild -s macos/installer/dmg_settings.py -D app_path=... -D background=... -D volume_icon=...

app_path = defines.get('app_path', 'build/macos/Build/Products/Release/asbpub_app.app')
bg_path = defines.get('background')
vol_icon = defines.get('volume_icon')

format = 'UDZO'
compression_level = 9

files = [app_path]
symlinks = {'Applications': '/Applications'}

if bg_path:
    background = bg_path

if vol_icon:
    icon = vol_icon

window_rect = ((200, 200), (660, 420))
default_view = 'icon-view'
show_status_bar = False
show_tab_view = False
show_toolbar = False
show_pathbar = False
show_sidebar = False

icon_size = 104
text_size = 13

icon_locations = {
    'AsbPub.app': (180, 215),
    'Applications': (480, 215),
}
