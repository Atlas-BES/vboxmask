# vboxmask

`VBoxManage` configuration that masks a VirtualBox VM's hardware/VM fingerprints and
presents it as an ordinary consumer laptop. Written for VirtualBox 7.2.x on NixOS.

Two scripts are provided:

| File | Purpose |
|---|---|
| `spoof.sh` | Applies a full laptop hardware-spoof profile (BIOS/SMBIOS/ACPI/CPU/disk/NIC/UUID/resolution). |
| `set-resolution.sh` | Changes only the display resolution, without touching any spoof settings. |

Both scripts automatically detect the installed VirtualBox VMs (`VBoxManage list vms`)
and show a TUI menu to pick which VM to use.

`spoof.sh` includes a TUI laptop brand/model profile picker with 24 presets across 23
brands. The default/current profile is a **Lenovo ThinkPad T450s**:

| Component | Default profile (Lenovo ThinkPad T450s) |
|---|---|
| System / chassis | `LENOVO`, `ThinkPad T450s`, product `20BWS1EH00`, serial `PC0L9K3M`, type Notebook (10) |
| BIOS | `LENOVO`, version `JBET72WW (1.37 )`, release `03/14/2019`, SMBIOS 1.37 |
| Board | `LENOVO`, `20BWS1EH00`, `SDK0J40697 WIN`, serial `L1HF64N00A1` |
| CPU | `Intel Core i7-5600U` profile, 2 vCPUs, SMBIOS strings `Intel(R) Corporation` / `Intel(R) Core(TM) i7-5600U CPU @ 2.60GHz` |
| UUID | `b6a964a3-d45b-437f-9587-5ee8b4f81ff2` |
| Disk | AHCI port 0: `SAMSUNG MZ7LN512HCHP-000L1`, serial `S1Z5NYAG812345`, FW `EXT41B6Q`, 512 GiB (resize menu / growth-only), non-rotational |
| NIC | `82545EM` (Intel e1000), MAC `00:1B:21:A4:C7:E2` (Intel OUI; not VirtualBox's `08:00:27`) |
| ACPI | OEM ID `LENOVO`, table ID `TPAD`, creator `INTL` |
| Platform | chipset `ich9`, EFI firmware, HPET on, `paravirt-provider=none`, HDA audio, PS/2 input, xHCI + EHCI, clipboard/drag&drop off |
| Display | `1280x720` (720p 16:9) via EFI `GraphicsResolution` |
| Boot | VirtualBox firmware logo suppressed; boot order disk → dvd → floppy |

## Usage

### VM selection (both scripts)

Both scripts query `VBoxManage list vms` for installed VMs. On an interactive terminal a
numbered TUI menu lists each VM with its state, e.g.:

```
Select VirtualBox VM:
   1) Windows 11 (poweroff)
   0) Quit
```

Pass `-v/--vm NAME` to skip the VM menu and select one explicitly.

Non-interactive behavior (no TTY): if only one VM is installed it is selected
automatically; if several are installed you must pass `-v/--vm NAME` or the script exits
with the list of VMs.

```bash
./spoof.sh           -v "Windows 11" ...
./set-resolution.sh  -v "Windows 11" ...
```

### Apply the full spoof (`spoof.sh`)

```bash
./spoof.sh                                    # TUI: pick VM, profile, resolution, then apply
./spoof.sh -l                                 # list profiles (alias: --list-profiles)
./spoof.sh -b dell-xps15-9550 -r 1280x720     # pick profile by ID (-b = --brand = --profile)
./spoof.sh -p "HP Omen 15 (2016)" -r host     # pick profile by label; host's resolution
./spoof.sh -r 1280x720                        # non-interactive: current profile + resolution
./spoof.sh -r host                            # use the host display's current resolution
./spoof.sh -d keep -r 1280x720                # do not resize the VDI at all
./spoof.sh -d 256 -r 1280x720                 # resize VDI to 256 GiB (growth-only)
./spoof.sh -v "Windows 11" -r 1280x720        # explicit VM, no VM menu
./spoof.sh -m                                 # force interactive profile/resolution/disk menus
./spoof.sh -h                                 # help
```

Options:
- `-v, --vm NAME` — VM name (skip VM menu)
- `-p, --profile NAME` / `-b, --brand NAME` — profile ID or label, case-insensitive (skip profile menu)
- `-r, --resolution R` — `WxH` or `host` (skip resolution menu)
- `-d, --disk-gib N|keep` — resize VDI to N GiB (1-2048, growth-only) or `keep` to leave the current capacity unchanged; without `-d` non-interactive runs also keep the current size. Aliases: `--disk-size`, `--disk`.
- `-m, --menu` — force TUI profile/resolution/disk menus even without a TTY
- `-l, --list-profiles` — print all profile IDs and labels, then exit
- `-h, --help`

On an interactive terminal the script presents, in order:

1. **VM menu** — pick an installed VirtualBox VM.
2. **Laptop profile menu** — pick the brand/model to spoof. The original
   **Lenovo ThinkPad T450s** is first and marked `(current)`.
3. **Resolution menu** — pick a display resolution (see Resolution below).
4. **Disk-size menu** — shown at the end: **Keep current (<actual size>) - do not
   resize**, popular sizes (64, 128, 256, 512, 1024, 2048 GiB), or a custom size
   (1-2048 GiB). The current size shown is read from the VDI's actual capacity; **Keep
   current** leaves the disk at whatever size it already is (e.g. 64 GiB stays 64 GiB).
   Resizing is growth-only; choosing a size at or below the current capacity prints a
   notice and does not shrink the VDI.

Without a TTY the script uses the current ThinkPad T450s profile and `1280x720`, and
leaves the disk at its existing capacity unless `-d N` is given (`-d keep` also skips
resizing).

#### Included profiles

Profile IDs and labels (`./spoof.sh --list-profiles`):

```
lenovo-t450s                     Lenovo ThinkPad T450s (current)
lenovo-t460p                     Lenovo ThinkPad T460p
dell-xps15-9550                  Dell XPS 15 9550
hp-omen15-2016                   HP Omen 15 (2016)
asus-rog-gl702zc                 ASUS ROG Strix GL702ZC (AMD)
acer-nitro5-an515-54             Acer Nitro 5 AN515-54
msi-ge62-6qf                     MSI GE62 6QF Apache Pro
razer-blade15-2018               Razer Blade 15 (2018)
apple-mbp15-2011                 Apple MacBook Pro 15 (Early 2011)
microsoft-surface-laptop3-15     Microsoft Surface Laptop 3 15
samsung-notebook9-pro15          Samsung Notebook 9 Pro 15
toshiba-portege-x30d             Toshiba Portege X30-D
sony-vaio-f-series               Sony VAIO F Series (2011)
huawei-matebook-x-pro            Huawei MateBook X Pro (2018)
xiaomi-mi-notebook-pro15         Xiaomi Mi Notebook Pro 15
gigabyte-aero15x                 Gigabyte Aero 15X v8
lg-gram-14z980                   LG Gram 14Z980
fujitsu-lifebook-u938            Fujitsu LifeBook U938
panasonic-letsnote-cfsv7         Panasonic Let's Note CF-SV7
framework-laptop13               Framework Laptop 13 (2021)
system76-lemur-pro               System76 Lemur Pro (lemp10)
alienware-m15-r2                 Alienware m15 R2
dynabook-portege-x30lg           Dynabook Portege X30L-G
clevo-p650rs-g                   Clevo P650RS-G
```

Each profile is a key=value block in `profile_blob()` in `spoof.sh` (IDs are listed in
`profile_ids()`). A profile sets:

- BIOS: `bios_vendor`, `bios_version`, `bios_date`, `bios_major`, `bios_minor`
- System/SMBIOS: `sys_vendor`, `sys_product`, `sys_version`, `sys_serial`, `sys_sku`,
  `sys_family`, `sys_uuid`
- Board: `board_vendor`, `board_product`, `board_version`, `board_serial`
- Chassis (optional, defaults shown): `chassis_vendor` (system vendor), `chassis_type`
  (10), `chassis_version` (`None`), `chassis_serial` (system serial), `chassis_asset_tag`
  (`No Asset Tag`)
- Processor: `proc_manufacturer`, `proc_version`, `cpu_profile`, `cpus` (default 2),
  `memory` (MB, default 4096)
- OEM strings: `oem_ver` (default system vendor), `oem_rev` (default
  `1S<sys_product><sys_serial>`)
- Board defaults: `board_asset_tag` (`No Asset Tag`), `board_loc_in_chass`
  (`Not Available`), `board_type` (10)
- ACPI: `acpi_oem`, `acpi_tab`, `acpi_creator`
- Disk: `disk_model`, `disk_serial`, `disk_fw` (capacity is never changed implicitly;
  resize only via the TUI disk menu or `-d N`, growth-only)
- NIC: `mac`, `nic_type` (default 82545EM)

VirtualBox ships a limited set of built-in CPU profiles
(`VBoxManage list cpu-profiles`), so profiles use the closest available one and matching
mobile CPU DMI strings — e.g. `Intel Core i7-6700K` for 6th–10th gen Intel mobile CPUs,
`AMD Ryzen 7 1800X Eight-Core` for Ryzen laptops, `Intel Core i7-2635QM` for the 2011
MacBook/VAIO.

To add or adjust a profile: add an entry to `profile_blob()` and its ID to `profile_ids()`.
All required keys are validated by `load_profile()`. Keep the serial/model lengths within
the AHCI limits: serial ≤ 20 chars, model ≤ 40, firmware ≤ 8; ACPI OEM ID ≤ 6 chars, table
ID exactly 4, creator ID ≤ 4. Changing the profile changes the hardware UUID/SMBIOS and
therefore resets Windows activation.

### Change only the resolution (`set-resolution.sh`)

`set-resolution.sh` changes the display resolution without touching any hardware spoof
settings, using the same resolution list and TUI menu. It requires the VM to be powered
off.

```bash
./set-resolution.sh                   # TUI: pick VM, then resolution
./set-resolution.sh -r 1366x768       # set a specific resolution
./set-resolution.sh -r host           # use the host display's current resolution
./set-resolution.sh -v NAME -r host   # explicit VM, no VM menu
./set-resolution.sh -m                # force the resolution menu even without a TTY
./set-resolution.sh -h                # help
```

Options: `-v/--vm NAME`, `-r/--resolution WxH|host`, `-m/--menu`, `-h/--help`.

`host` detection supports KDE Plasma (`kscreen-doctor`), X11 (`xrandr`), Sway
(`swaymsg`), `wlr-randr`, and falls back to the preferred DRM mode under
`/sys/class/drm/card*-*/modes`. On this machine the host resolution is `1920x1080`.
Non-interactive `./set-resolution.sh` with no arguments prints the current resolution
(after VM selection).

Requirements:

- The selected VM must be **powered off** (`poweroff`).
- Both scripts are idempotent; re-running re-applies the same values.
- Run as the user that owns the VM (needs write access to the VM's folder).

### Resolution

The resolution is set with:

```bash
VBoxManage setextradata "$VM" "CustomVideoMode1" "${RESOLUTION}x32"
VBoxManage setextradata "$VM" "VBoxInternal/Devices/efi/0/Config/GraphicsResolution" "$RESOLUTION"
```

For EFI firmware this selects the GOP framebuffer mode during boot, and Windows' Basic
Display Adapter keeps that mode on the desktop — no Guest Additions needed. (The older
`controlvm setvideomodehint` path requires Guest Additions and does not work here.)
Both scripts accept `-r host` and offer a **Host resolution** menu entry to copy the host
display's current resolution.

Menu resolutions include 720p, 1366x768, 1600x900, 1360x768, 1080p, 1440p, 4K UHD,
1280x800, 1440x900, 1680x1050, 1920x1200, 1024x768, 1280x1024, 1600x1200, plus **Host
resolution**, **Custom** (any `WxH`) and **Keep current**.

`CustomVideoMode1` registers the requested mode in VirtualBox's VBE custom-mode list,
which the EFI GOP driver (`VBoxVgaDxe`) also reads. This is required for resolutions not
in the firmware's built-in table (e.g. `1366x768`, `1360x768`); without it the firmware
silently falls back to `1024x768`. Arbitrary `WxH` values work as long as they fit in the
128 MB VRAM (`W * H * 4 <= 128 MiB`); the scripts check this.

**Changing resolution inside Windows (Display Settings dropdown):** without a display
driver, Windows' Microsoft Basic Display Adapter only exposes the single active UEFI GOP
mode, so the resolution dropdown is greyed out. The firmware's GOP does advertise a large
built-in mode table plus 16 custom slots, but Windows does not present them as choices.

- To switch resolutions without Guest Additions: re-run `set-resolution.sh` (or `spoof.sh`)
  with another resolution and reboot the VM.
- To get a real multi-resolution dropdown inside Windows, install Guest Additions
  (`VBoxVideo`/`VBoxGuest`). That reintroduces VM fingerprints (`vboxguest.sys`,
  `vboxvideo.sys`, VirtualBox graphics device/services/registry keys), which conflicts with
  the masking goal of this project.

## Important VirtualBox 7.2 gotchas

- **EFI firmware uses a different DMI path.** With `--firmware=efi`, SMBIOS keys go under
  `VBoxInternal/Devices/efi/0/Config/Dmi*`. Setting them under the classic
  `VBoxInternal/Devices/pcbios/0/Config/...` path forces VirtualBox to construct a
  `pcbios` device that aborts startup with:
  `Configuration error: Querying "BootDevice0" as a string failed`.
  The scripts use the `efi` path. (If you switch the VM to `--firmware=bios`, move the keys
  to the `pcbios` path.)
- **Disk identity** goes under `VBoxInternal/Devices/ahci/0/Config/Port0/{SerialNumber,ModelNumber,FirmwareRevision}`.
- **ACPI OEM strings** go under `VBoxInternal/Devices/acpi/0/Config/` (`AcpiOemId` ≤ 6 chars,
  `AcpiOemTabId` exactly 4 chars, `AcpiCreatorId` ≤ 4).
- `setextradata` without a value deletes the key.
- Disk resize (`modifymedium --resize`) is growth-only and one-way: the VDI cannot be
  shrunk back. It is sparse, so host disk usage stays near the used amount. Use the
  disk-size menu's **Keep current** option or `-d keep` to skip resizing.
- `--hardware-uuid` plus `DmiSystemUuid` should match (profiles set both from `sys_uuid`).
  Changing them changes the Windows hardware hash, so **Windows activation resets**.

## Verification

```bash
./spoof.sh --list-profiles
VBoxManage showvminfo "Windows 11" --machinereadable | \
  grep -E '^(chipset|firmware|cpu-profile|cpus|paravirtprovider|hardwareuuid|macaddress1|nictype1|mouse|keyboard|SATA-nonrotational)'
VBoxManage getextradata "Windows 11" enumerate
VBoxManage getextradata "Windows 11" "VBoxInternal/Devices/efi/0/Config/GraphicsResolution"
```

The default profile was booted headless after applying the script and reached the
Windows 11 desktop; the runtime log (`~/VirtualBox VMs/Windows 11/Logs/VBox.log`) showed the
spoofed `Dmi*` values under `/Devices/efi/0/Config/`.

## Rollback

Before the spoof was first applied, the original VM definition was copied to:

```
~/VirtualBox VMs/Windows 11/Windows 11.vbox.pre-spoof.bak
```

To roll back settings other than the disk resize, power off the VM, stop `VBoxSVC`, copy
the backup over `Windows 11.vbox`, and restart VirtualBox. A fresh pre-change copy can be
made at any time with `cp "Windows 11.vbox" "Windows 11.vbox.bak"` while the VM is off.
Because disk resize is growth-only, the VDI virtual size cannot be shrunk back.

## Guest-side cleanup (must be done inside Windows)

VirtualBox settings cannot remove these:

1. **Guest Additions** — uninstall "Oracle VirtualBox Guest Additions" if present; remove
   `VBox*` drivers/services (`pnputil /enum-drivers | findstr /i vbox`, `VBoxService`,
   `VBoxTray`).
2. **Unattended install leftovers** — `C:\Windows\Panther\Unattend.xml`,
   `C:\Windows\Panther\unattend\*`, `C:\Windows\Setup\Scripts\SetupComplete.cmd`,
   `C:\vboxpostinstall.log`, and `HKLM\SOFTWARE\Oracle`.
3. **Disk partition** — the VDI is resized (512 GiB by default) but the installed partition
   may still be ~14 GB; extend it in Disk Management or `diskpart` (`extend`).
4. Reactivate Windows after a hardware/profile change if needed.

## Remaining VM fingerprints

These cannot be hidden by configuration alone:

- `VMMDev` PCI device `80EE:CAFE` (VirtualBox Guest Device) is always present.
- Graphics adapter is `80EE:BE01` (VBoxSVGA); there is no Intel GPU emulation. Without
  Guest Additions Windows labels it "Microsoft Basic Display Adapter", but the PCI ID stays.
- No Wi-Fi emulation; only the emulated e1000 Ethernet adapter.
- Some ACPI table contents still reference `VBOX` beyond the OEM IDs.
- VirtualBox's TPM 2.0 implementation is present, but Secure Boot reports disabled unless
  NVRAM keys are enrolled.
- Verify the CPUID hypervisor-present bit inside the guest (e.g. Sysinternals Coreinfo).
  `paravirt-provider=none` removes the Hyper-V leaves; `--cpuid-set` / `--cpuid-remove` are
  available if further masking is needed.
