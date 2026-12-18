IO-Link Schema Tool V27.19
=========================

INSTALL (once, no admin rights needed)
1. Extract the zip and double-click "Install.bat".
   (If Windows asks "Run?" -> click Run.)
2. Done: shortcut "IO-Link Schema Tool" (ifm icon) on your desktop and in the Start menu.
   Opens as its own Edge window. Keep this folder (e.g. in OneDrive): your schemas and photos are saved in it.

If the installer still shows a red "not digitally signed" error:
   right-click the zip -> Properties -> tick "Unblock" -> OK, extract again, run Install.bat.

Without installing: just double-click "IO-Link Schema Tool.html".
Installing a newer version later: run Install.bat again -> schemas and My parts are kept.

UPDATES (from V20)
- The tool checks at start and every minute. When a new version is published, it shows a message in the middle of the screen
  with what's new. Click "Update now": the tool installs it and restarts by itself.
  Projects, IMG and My parts are never touched.
- This works when you start the tool with its desktop shortcut. HTML opened directly:
  the message offers "Download" -> extract over this folder and run Install.bat.
- Check by hand: click the "Check for updates" button under the title.
- Updating from V19 or older to V20: once by hand (run Install.bat of V20).

FEEDBACK (from V27)
- Click "Feedback" under the title: your own mail program opens a new mail to
  thomas.van.damme@ifm.com with a short template. Write the bug or the request, attach
  screenshots or the schema file (Save, Ctrl+S) if you like, and send it yourself.
  The tool itself sends nothing.

WHERE IS MY DATA?
- In THIS folder (keep it, e.g. in OneDrive), when you start the tool with its desktop shortcut:
    Projects\<title>.json           your schemas (same format as Ctrl+S files)
    IMG\<article code>.avif/.png    all photos: from ifm, from a URL, added manually, pasted
    My parts\<type> - <name>.json   your own parts (one file per part)
  Install.bat creates these folders. On every PC that uses this OneDrive folder: run
  Install.bat once from this folder. Changes from another PC appear when you click back
  into the tool. Don't edit the SAME schema on two PCs at the same time.
- Older versions kept schemas in Edge or in a "Schemas" folder: they are copied into
  Projects automatically the first time (the old copy stays as a backup).
- Another folder: sidebar -> "Choose other folder..." (Edge asks to allow editing:
  choose "Allow on every visit"). "Use default folder" switches back.
- Opening "IO-Link Schema Tool.html" directly (not via the shortcut): no helper, so the
  tool saves in Edge's database on this PC only, unless you choose a folder.
- What's new in each version: click the version number next to the title.

SHARING SCHEMAS
- Save (Ctrl+S)   -> .json project file (Ctrl+Shift+S = save as new file)
- Open (Ctrl+O)   -> open a .json file (or drop it onto the window)
- Tip: save into a shared Teams/SharePoint folder so colleagues can open them.
- A project file also carries the custom parts it uses. When a colleague opens it,
  the tool offers to add those parts to his My parts.

MY PARTS (your own sensors, actuators, modules ...)
- Type a custom sensor/actuator name and press Add -> added AND remembered (★).
- Any component (renamed, own ports, own photo): select it -> "Save to My parts".
- Search all parts: field "Search parts" at the top of the palette (Ctrl+F).

SHARING A PARTS LIBRARY
- Sidebar "My parts library" -> Export  = file ifm-parts-library_<date>.json
- Colleague: Import (or drop the file on the window). Importing again updates parts
  with the same name, it never creates duplicates.
- Each imported library is listed by name; "Remove" next to a library removes
  all its parts at once, after a confirmation (your own parts are not affected).
- Libraries\example-library.json shows the file format (for building big libraries).

PHOTOS FROM IFM.COM
- Select a component -> "Get from ifm". The tool takes the article code from the label
  (e.g. AL1336), looks it up on ifm.com, puts the photo on the component and shows the
  photo address in the "URL:" field below the button.
- With a project folder the photo is also saved as IMG\<code>.avif in that folder, and
  "Get from ifm" first looks there (downloaded once, then also offline and on your other PCs).
- Not found / error -> a message in the sidebar; add the photo manually with "+ Add photo".
- URL field: paste any photo address and press Enter to load it.
- You can also paste (Ctrl+V) or drag a photo onto a selected component.

PHOTO HELPER (started by the desktop shortcut)
- A web page may not read ifm.com or your folders itself, so a small helper program does it:
  ifm-helper.ps1 (PowerShell, part of Windows, nothing extra to install).
- It runs hidden in the background, only listens on this PC (127.0.0.1, port 47811), only
  reads ifm.com and only reads/writes this tool folder. Every request needs a secret key that
  only the shortcut passes to the tool, and the helper only answers the tool itself (requests
  from web pages are refused).
- Get from ifm: the helper asks ifm.com (through the company proxy, with your Windows
  sign-in). If the ifm.com website protection refuses that ("Access Denied" / 403), the tool
  says so at once and offers "Open product page": drag the photo from that page onto the tool.
- Problems? The log is %LOCALAPPDATA%\IO-Link Schema Tool\helper.log
- It keeps running until you log off. To stop it: Task Manager -> Windows PowerShell -> End task.
- After installing a new version: close the tool and start it again with the shortcut.

EXPORT FOR CUSTOMERS
- PNG / SVG image, or Print -> paper or "Save as PDF".

CONTROLS
- Cable: click a port -> right-click = corner point -> left-click the target port. Esc = cancel.
  The last leg into the port is always straightened automatically.
- # button or G = grid on/off (components and corner points snap to it; Shift+drag = free).
- S while drawing a cable = Y-splitter (pin 4 / pin 2). R = rotate splitter 45 degrees.
- Ctrl+D = duplicate, Ctrl+Z / Ctrl+Y = undo / redo.
- Cable corner points: select a cable, drag a corner point (snaps to the grid, cable stays
  straight, Shift = free). Double-click the cable = add a point, double-click a point = remove.
  Moving components, labels or frames keeps cables horizontal/vertical.
- Cable to a text label: select the label, click one of its 4 dots, then click a port
  (or end a cable on a label: its dots show while drawing).
- Ctrl+C = copy, Ctrl+X = cut, Ctrl+V = paste (follows the mouse, click to place).
  Works on a component, a frame (with everything inside), a text, or a cable (copied with
  its 2 components). Paste also works in another schema.
- Middle mouse button drag = pan, mouse wheel = zoom.
- Drag a frame by its title bar = everything inside moves along (Alt+drag = frame only).

CABLE TYPES AND PROTOCOLS
- Select a cable -> "Cable type": Ethernet OT (green), IoT / IT Ethernet (blue), CAN (purple),
  Safety bus (orange, dashed), Encoder (brown), DI, DO, AI, AO, IO-Link, power.
- Ethernet OT, CAN, Safety bus and Encoder also have a "Protocol" list (e.g. Profinet, EtherCAT,
  CANopen, J1939, FSoE, HTL). The protocol name is shown as the cable label.
  Older schemas: an Ethernet OT cable without a protocol is Profinet.

NEW PARTS
- Network & PLC -> "CAN bus line": a horizontal bus with 2-10 taps (choose the number in the
  panel) and a 120 ohm terminator at each end.
- Gateways & IT: CR3171, AE2100, AE2400 (2x Ethernet, CAN, power, 4G/WiFi; rename freely), and
  symbols for Cloud (moneo cloud / AWS / Azure / custom name), On-premises server, IT / PC,
  MQTT broker and OPC UA server.
- Text & frames -> "Image frame": a photo or floor plan as background, always behind everything.
  Add the photo in the panel (or paste / drop it while the frame is selected), set the opacity
  (default 40%), drag the corner to resize, and Lock it so it can't be moved by accident
  (click the lock badge to select it again). It is part of the PNG / SVG export.
  With a project folder the original photo is also saved in IMG.

VALVES (port names as on datasheets)
- Y1 / Y2 = coil, driven by a DO (orange).  S1 / S2 = position feedback, to a DI (blue).

UNINSTALL
Delete the shortcuts and the folder %LOCALAPPDATA%\IO-Link Schema Tool
