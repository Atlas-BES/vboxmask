#!/usr/bin/env bash
# Spoofs a VirtualBox VM (currently "Windows 11") as a consumer laptop.
# Includes a TUI laptop-brand/model profile picker with presets for 20+ brands.
# Re-running is idempotent. VM must be powered off.
#
# Usage:
#   ./spoof.sh                  # TUI menu: pick VM, laptop profile, resolution
#   ./spoof.sh -b dell-xps15-9550 -r 1280x720
#   ./spoof.sh -p "HP Omen 15 (2016)" -r host
#   ./spoof.sh -v "Windows 11" # pick the VM explicitly (skip VM menu)
#   ./spoof.sh -d keep -r 1280x720  # do not resize the VDI
#   ./spoof.sh --list-profiles # list available laptop profiles
#   ./spoof.sh --help
set -euo pipefail
VM=""
VM_ARG=""
PROFILE_ID="lenovo-t450s"
PROFILE_ARG=""
DEFAULT_PROFILE="lenovo-t450s"
EFI="VBoxInternal/Devices/efi/0/Config"     # EFI firmware path (this VM uses EFI)
ACPI="VBoxInternal/Devices/acpi/0/Config"
AHCI="VBoxInternal/Devices/ahci/0/Config/Port0"
DEFAULT_RES="1280x720"                      # 720p 16:9
RESOLUTION=""
DISK_ARG=""
DISK_GIB=""
DISK_KEEP=0

usage() {
  cat <<EOF
Usage: $(basename "$0") [options]

Applies a laptop spoof profile to a VirtualBox VM.
The VM must be powered off.

Options:
  -v, --vm NAME          Use the VirtualBox VM named NAME (skip the VM menu)
  -p, --profile NAME     Use laptop profile NAME (ID or label, skip the menu)
  -b, --brand NAME       Alias for --profile
  -r, --resolution R     Set display resolution without showing the TUI menu.
                         R is WxH (e.g. 1280x720, 1366x768, 1920x1080) or
                         "host" to use the host display's current resolution.
  -d, --disk-gib N|keep  Resize the VDI to N GiB (1-2048, growth-only) or
                         "keep" to leave the current capacity unchanged
                         (skip the disk-size menu).
  -m, --menu             Force the interactive menus
  -l, --list-profiles    List available laptop spoof profiles and exit
  -h, --help             Show this help

Installed VirtualBox VMs are detected with 'VBoxManage list vms'. On an
interactive terminal a VM selection menu is shown first, then a laptop
brand/model profile menu, then a resolution menu, then a disk-size menu.
Without a TTY the current ThinkPad T450s profile and 1280x720 are used and
the disk is left at its current size unless overridden with options.
EOF
}

# Built-in common resolutions (WxH + description)
RES_OPTIONS=(
  "1280x720   720p 16:9"
  "1366x768   768p 16:9 laptop"
  "1600x900   900p 16:9 laptop"
  "1920x1080  1080p 16:9"
  "1360x768   16:9 (older TV/laptop)"
  "2560x1440  1440p 16:9"
  "3840x2160  4K UHD 16:9"
  "1280x800   16:10 laptop"
  "1440x900   16:10 laptop"
  "1680x1050  16:10 laptop"
  "1920x1200  16:10 laptop"
  "1024x768   4:3"
  "1280x1024  5:4"
  "1600x1200  4:3"
)

valid_res() { [[ "$1" =~ ^[0-9]+x[0-9]+$ ]]; }

detect_vms() {
  VBoxManage list vms 2>/dev/null | sed -n 's/^"\(.*\)" {[0-9a-fA-F-]*}$/\1/p'
}

choose_vm() {
  local -a vms=()
  local i choice st
  mapfile -t vms < <(detect_vms)
  if [ "${#vms[@]}" -eq 0 ]; then
    echo "error: no VirtualBox VMs registered" >&2
    exit 1
  fi
  while true; do
    echo
    echo "Select VirtualBox VM:"
    for i in "${!vms[@]}"; do
      st=$(VBoxManage showvminfo "${vms[$i]}" --machinereadable 2>/dev/null | sed -n 's/^VMState="\(.*\)"$/\1/p' || true)
      printf '  %2d) %s (%s)\n' "$((i + 1))" "${vms[$i]}" "${st:-unknown}"
    done
    echo "   0) Quit"
    if ! read -r -p "Choice: " choice; then echo; exit 0; fi
    case "$choice" in
      0) echo "Aborted."; exit 0 ;;
      ''|*[!0-9]*) echo "Invalid choice."; continue ;;
    esac
    if [ "$choice" -ge 1 ] && [ "$choice" -le "${#vms[@]}" ]; then
      VM="${vms[$((choice - 1))]}"
      return 0
    fi
    echo "Invalid choice."
  done
}

# --- Laptop spoof profiles -------------------------------------------------
# Each profile is a key=value block. The first profile is the original ThinkPad
# T450s settings. VirtualBox only ships a limited set of built-in CPU profiles
# (see: VBoxManage list cpu-profiles); profiles use the closest available one
# and matching mobile CPU DMI strings.
profile_ids() {
  printf '%s\n' \
    lenovo-t450s \
    lenovo-t460p \
    dell-xps15-9550 \
    hp-omen15-2016 \
    asus-rog-gl702zc \
    acer-nitro5-an515-54 \
    msi-ge62-6qf \
    razer-blade15-2018 \
    apple-mbp15-2011 \
    microsoft-surface-laptop3-15 \
    samsung-notebook9-pro15 \
    toshiba-portege-x30d \
    sony-vaio-f-series \
    huawei-matebook-x-pro \
    xiaomi-mi-notebook-pro15 \
    gigabyte-aero15x \
    lg-gram-14z980 \
    fujitsu-lifebook-u938 \
    panasonic-letsnote-cfsv7 \
    framework-laptop13 \
    system76-lemur-pro \
    alienware-m15-r2 \
    dynabook-portege-x30lg \
    clevo-p650rs-g
}

profile_blob() {
  case "$1" in
    lenovo-t450s)
      cat <<'EOF'
label=Lenovo ThinkPad T450s
bios_vendor=LENOVO
bios_version=JBET72WW (1.37 )
bios_date=03/14/2019
bios_major=1
bios_minor=37
sys_vendor=LENOVO
sys_product=20BWS1EH00
sys_version=ThinkPad T450s
sys_serial=PC0L9K3M
sys_sku=LENOVO_MT_20BW_BU_Think_FM_ThinkPad T450s
sys_family=ThinkPad T450s
sys_uuid=b6a964a3-d45b-437f-9587-5ee8b4f81ff2
board_vendor=LENOVO
board_product=20BWS1EH00
board_version=SDK0J40697 WIN
board_serial=L1HF64N00A1
proc_manufacturer=Intel(R) Corporation
proc_version=Intel(R) Core(TM) i7-5600U CPU @ 2.60GHz
cpu_profile=Intel Core i7-5600U
cpus=2
memory=4096
acpi_oem=LENOVO
acpi_tab=TPAD
acpi_creator=INTL
disk_model=SAMSUNG MZ7LN512HCHP-000L1
disk_serial=S1Z5NYAG812345
disk_fw=EXT41B6Q
nic_type=82545EM
mac=001B21A4C7E2
oem_ver=LENOVO
oem_rev=1S20BWS1EH00PC0L9K3M
EOF
      ;;
    lenovo-t460p)
      cat <<'EOF'
label=Lenovo ThinkPad T460p
bios_vendor=LENOVO
bios_version=N1QET80W (1.35 )
bios_date=05/24/2019
bios_major=1
bios_minor=35
sys_vendor=LENOVO
sys_product=20FW003MUS
sys_version=ThinkPad T460p
sys_serial=PF0ABC12
sys_sku=LENOVO_MT_20FW_BU_Think_FM_ThinkPad T460p
sys_family=ThinkPad T460p
sys_uuid=3f2c1a54-7b8e-4c91-9a12-6d5e4f3a2b10
board_vendor=LENOVO
board_product=20FW003MUS
board_version=SDK0J40697 WIN
board_serial=L1HF64N00B2
proc_manufacturer=Intel(R) Corporation
proc_version=Intel(R) Core(TM) i7-6700HQ CPU @ 2.60GHz
cpu_profile=Intel Core i7-6700K
cpus=4
memory=4096
acpi_oem=LENOVO
acpi_tab=TPAD
acpi_creator=INTL
disk_model=SAMSUNG MZVLV512HCJH-000L2
disk_serial=S2K5NXAG123456
disk_fw=EXT41B6Q
nic_type=82545EM
mac=001B21B2C3D4
oem_ver=LENOVO
oem_rev=1S20FW003MUSPF0ABC12
EOF
      ;;
    dell-xps15-9550)
      cat <<'EOF'
label=Dell XPS 15 9550
bios_vendor=Dell Inc.
bios_version=1.15.0
bios_date=01/08/2020
bios_major=1
bios_minor=15
sys_vendor=Dell Inc.
sys_product=XPS 15 9550
sys_version=XPS 15 9550
sys_serial=JF0ABC12
sys_sku=078B
sys_family=XPS
sys_uuid=5b0e7a11-2c43-4d8e-9f61-0a1b2c3d4e5f
board_vendor=Dell Inc.
board_product=0N7N9W
board_version=A00
board_serial=/9G8ABCD/1
proc_manufacturer=Intel(R) Corporation
proc_version=Intel(R) Core(TM) i7-6700HQ CPU @ 2.60GHz
cpu_profile=Intel Core i7-6700K
cpus=4
memory=4096
acpi_oem=DELL
acpi_tab=CBX3
acpi_creator=INTL
disk_model=SAMSUNG PM951 NVMe 512GB
disk_serial=S29NNAAG123456
disk_fw=BXVLV0CQ
nic_type=82545EM
mac=001422A1B2C3
oem_ver=Dell Inc.
oem_rev=1SXPS159550JF0ABC12
EOF
      ;;
    hp-omen15-2016)
      cat <<'EOF'
label=HP Omen 15 (2016)
bios_vendor=HP
bios_version=F.42
bios_date=07/15/2019
bios_major=1
bios_minor=42
sys_vendor=HP
sys_product=15-ax002TX
sys_version=OMEN by HP Laptop
sys_serial=5CD6512ABC
sys_sku=W2N30UA#ABA
sys_family=OMEN
sys_uuid=6c1d2e3f-4a5b-4c6d-8e7f-9a0b1c2d3e4f
board_vendor=HP
board_product=820D
board_version=KBC Version 86.1A
board_serial=P7C12345ABCD
proc_manufacturer=Intel(R) Corporation
proc_version=Intel(R) Core(TM) i7-6700HQ CPU @ 2.60GHz
cpu_profile=Intel Core i7-6700K
cpus=4
memory=4096
acpi_oem=HPQOEM
acpi_tab=CN15
acpi_creator=INTL
disk_model=SAMSUNG MZ7LN512HCHP-000H1
disk_serial=S1Z5NYAG654321
disk_fw=EXT41B6Q
nic_type=82545EM
mac=3CD92BA1B2C3
oem_ver=HP
oem_rev=1S15-ax002TX5CD6512ABC
EOF
      ;;
    asus-rog-gl702zc)
      cat <<'EOF'
label=ASUS ROG Strix GL702ZC (AMD)
bios_vendor=American Megatrends Inc.
bios_version=GL702ZC.309
bios_date=11/14/2018
bios_major=3
bios_minor=9
sys_vendor=ASUSTeK COMPUTER INC.
sys_product=GL702ZC
sys_version=1.0
sys_serial=J9N0CV12A345678
sys_sku=ASUS-ROG-STRX-GL702ZC
sys_family=ROG Strix
sys_uuid=7d2e3f4a-5b6c-4d7e-9f80-a1b2c3d4e5f6
board_vendor=ASUSTeK COMPUTER INC.
board_product=GL702ZC
board_version=1.0
board_serial=BS12345678
proc_manufacturer=Advanced Micro Devices, Inc.
proc_version=AMD Ryzen 7 1700 Eight-Core Processor
cpu_profile=AMD Ryzen 7 1800X Eight-Core
cpus=8
memory=4096
acpi_oem=ASUS
acpi_tab=GL70
acpi_creator=INTL
disk_model=SAMSUNG MZVLW512HMJP-00000
disk_serial=S3T7NX0K123456
disk_fw=CXY7501Q
nic_type=82545EM
mac=001BFCA1B2C3
oem_ver=ASUSTeK COMPUTER INC.
oem_rev=1SGL702ZCJ9N0CV12
EOF
      ;;
    acer-nitro5-an515-54)
      cat <<'EOF'
label=Acer Nitro 5 AN515-54
bios_vendor=Insyde Corp.
bios_version=V1.33
bios_date=07/02/2020
bios_major=1
bios_minor=33
sys_vendor=Acer
sys_product=Nitro AN515-54
sys_version=V1.33
sys_serial=NHQ71ABC1234
sys_sku=AN515-54-78XL
sys_family=Nitro 5
sys_uuid=8e3f4a5b-6c7d-4e8f-90a1-b2c3d4e5f607
board_vendor=Acer
board_product=Octavia_CM
board_version=V1.33
board_serial=NBQ71ABC1234
proc_manufacturer=Intel(R) Corporation
proc_version=Intel(R) Core(TM) i7-9750H CPU @ 2.60GHz
cpu_profile=Intel Core i7-6700K
cpus=6
memory=4096
acpi_oem=ACRSYS
acpi_tab=CML1
acpi_creator=INTL
disk_model=WDC PC SN520 SDAPNUW-512G
disk_serial=1933A0123456
disk_fw=20210000
nic_type=82545EM
mac=001EECA1B2C3
oem_ver=Acer
oem_rev=1SNitroAN515-54NHQ71ABC1234
EOF
      ;;
    msi-ge62-6qf)
      cat <<'EOF'
label=MSI GE62 6QF Apache Pro
bios_vendor=American Megatrends Inc.
bios_version=E16J5IMS.118
bios_date=05/10/2018
bios_major=1
bios_minor=18
sys_vendor=Micro-Star International Co., Ltd.
sys_product=GE62 6QF
sys_version=REV:1.0
sys_serial=MSI0123456789
sys_sku=MS-16J5
sys_family=GE Series
sys_uuid=9f4a5b6c-7d8e-4f90-a1b2-c3d4e5f60718
board_vendor=Micro-Star International Co., Ltd.
board_product=MS-16J5
board_version=REV:1.0
board_serial=BSS-0123456789
proc_manufacturer=Intel(R) Corporation
proc_version=Intel(R) Core(TM) i7-6700HQ CPU @ 2.60GHz
cpu_profile=Intel Core i7-6700K
cpus=4
memory=4096
acpi_oem=MSI
acpi_tab=16J5
acpi_creator=INTL
disk_model=SAMSUNG MZVLW512HMJP-00000
disk_serial=S3T7NX0K654321
disk_fw=CXY7501Q
nic_type=82545EM
mac=4CCC6AA1B2C3
oem_ver=Micro-Star International Co., Ltd.
oem_rev=1SGE62 6QFMSI0123456789
EOF
      ;;
    razer-blade15-2018)
      cat <<'EOF'
label=Razer Blade 15 (2018)
bios_vendor=Razer
bios_version=1.04
bios_date=09/12/2018
bios_major=1
bios_minor=4
sys_vendor=Razer
sys_product=Blade 15 (2018)
sys_version=1.0
sys_serial=BY1801A12345
sys_sku=RZ09-02385E52
sys_family=Blade
sys_uuid=a0b1c2d3-e4f5-4a6b-8c7d-9e0f1a2b3c4d
board_vendor=Razer
board_product=BETTY2
board_version=1.0
board_serial=MB12345678
proc_manufacturer=Intel(R) Corporation
proc_version=Intel(R) Core(TM) i7-8750H CPU @ 2.20GHz
cpu_profile=Intel Core i7-6700K
cpus=6
memory=4096
acpi_oem=RAZER
acpi_tab=BETT
acpi_creator=INTL
disk_model=SAMSUNG PM981 NVMe 512GB
disk_serial=S3T9NX0K123456
disk_fw=1B2QEXE7
nic_type=82545EM
mac=047F0EA1B2C3
oem_ver=Razer
oem_rev=1SBlade15BY1801A12345
EOF
      ;;
    apple-mbp15-2011)
      cat <<'EOF'
label=Apple MacBook Pro 15 (Early 2011)
bios_vendor=Apple Inc.
bios_version=MBP81.88Z.0055.B08.1103071200
bios_date=03/07/2011
bios_major=1
bios_minor=55
sys_vendor=Apple Inc.
sys_product=MacBookPro8,2
sys_version=1.0
sys_serial=C02F1J9KDNCR
sys_sku=MacBookPro8,2
sys_family=MacBook Pro
sys_uuid=b1c2d3e4-f5a6-4b7c-9d8e-0f1a2b3c4d5e
board_vendor=Apple Inc.
board_product=Mac-94245A3940C91C80
board_version=1.0
board_serial=C02123456789
proc_manufacturer=Intel(R) Corporation
proc_version=Intel(R) Core(TM) i7-2635QM CPU @ 2.00GHz
cpu_profile=Intel Core i7-2635QM
cpus=4
memory=4096
acpi_oem=APPLE
acpi_tab=MACA
acpi_creator=INTL
disk_model=APPLE SSD TS512C
disk_serial=C0912345ABCD
disk_fw=TA01
nic_type=82545EM
mac=3C0754A1B2C3
oem_ver=Apple Inc.
oem_rev=1SMBP812C02F1J9KDNCR
EOF
      ;;
    microsoft-surface-laptop3-15)
      cat <<'EOF'
label=Microsoft Surface Laptop 3 15
bios_vendor=Microsoft Corporation
bios_version=13.104.140
bios_date=10/16/2019
bios_major=13
bios_minor=104
sys_vendor=Microsoft Corporation
sys_product=Surface Laptop 3
sys_version=124I:00036:00005:02C:01S
sys_serial=0123456789AB
sys_sku=Surface_Laptop_3_15_Commercial
sys_family=Surface
sys_uuid=c2d3e4f5-a6b7-4c8d-9e0f-1a2b3c4d5e6f
board_vendor=Microsoft Corporation
board_product=Surface Laptop 3
board_version=1.0
board_serial=M123456789ABCD
proc_manufacturer=Advanced Micro Devices, Inc.
proc_version=AMD Ryzen 7 3780U Microsoft Surface Edition
cpu_profile=AMD Ryzen 7 1800X Eight-Core
cpus=4
memory=4096
acpi_oem=MSFT
acpi_tab=MSLP
acpi_creator=MSFT
disk_model=SK hynix BC501 NVMe SK512
disk_serial=HY1234567890
disk_fw=80003C00
nic_type=82545EM
mac=7C1E52A1B2C3
oem_ver=Microsoft Corporation
oem_rev=1SSurfaceLaptop30123456789AB
EOF
      ;;
    samsung-notebook9-pro15)
      cat <<'EOF'
label=Samsung Notebook 9 Pro 15
bios_vendor=Samsung Electronics Co., Ltd.
bios_version=P05RAC
bios_date=08/05/2019
bios_major=5
bios_minor=0
sys_vendor=Samsung Electronics Co., Ltd.
sys_product=NP950XBE-X01US
sys_version=P05RAC
sys_serial=0F1A2B3C4D5E
sys_sku=NP950XBE-X01US
sys_family=Notebook 9 Pro
sys_uuid=d3e4f5a6-b7c8-4d9e-8f01-2b3c4d5e6f70
board_vendor=Samsung Electronics Co., Ltd.
board_product=NP950XBE
board_version=REV 1.0
board_serial=1234567890ABCD
proc_manufacturer=Intel(R) Corporation
proc_version=Intel(R) Core(TM) i7-8565U CPU @ 1.80GHz
cpu_profile=Intel Core i7-6700K
cpus=4
memory=4096
acpi_oem=SAMS
acpi_tab=NT9P
acpi_creator=INTL
disk_model=SAMSUNG MZVLB512HAJQ-000H1
disk_serial=S3TNNA0M123456
disk_fw=EXA73D1Q
nic_type=82545EM
mac=001E7DA1B2C3
oem_ver=Samsung Electronics Co., Ltd.
oem_rev=1SNP950XBE0F1A2B3C4D5E
EOF
      ;;
    toshiba-portege-x30d)
      cat <<'EOF'
label=Toshiba Portege X30-D
bios_vendor=TOSHIBA
bios_version=Version 4.20
bios_date=03/14/2019
bios_major=4
bios_minor=20
sys_vendor=TOSHIBA
sys_product=PORTEGE X30-D
sys_version=PD1325U-1PR
sys_serial=8B123456C
sys_sku=PT272U-00K001
sys_family=Portege
sys_uuid=e4f5a6b7-c8d9-4e0f-91a2-3b4c5d6e7f80
board_vendor=TOSHIBA
board_product=PORTEGE X30-D
board_version=1.0
board_serial=AB12345678
proc_manufacturer=Intel(R) Corporation
proc_version=Intel(R) Core(TM) i7-7600U CPU @ 2.80GHz
cpu_profile=Intel Core i7-6700K
cpus=2
memory=4096
acpi_oem=TOSH
acpi_tab=TECR
acpi_creator=INTL
disk_model=TOSHIBA THNSN5512GPU7
disk_serial=785S12345678
disk_fw=57HA4101
nic_type=82545EM
mac=001E4CA1B2C3
oem_ver=TOSHIBA
oem_rev=1SPORTEGEX30-D8B123456C
EOF
      ;;
    sony-vaio-f-series)
      cat <<'EOF'
label=Sony VAIO F Series (2011)
bios_vendor=INSYDE
bios_version=R1012Y2
bios_date=02/18/2011
bios_major=1
bios_minor=12
sys_vendor=Sony Corporation
sys_product=VPCF123FX
sys_version=C6047H7R
sys_serial=27512345678901
sys_sku=VPCF123FX
sys_family=VAIO
sys_uuid=f5a6b7c8-d9e0-4f1a-82b3-4c5d6e7f8091
board_vendor=Sony Corporation
board_product=VAIO
board_version=1.0
board_serial=1234567890
proc_manufacturer=Intel(R) Corporation
proc_version=Intel(R) Core(TM) i7-2630QM CPU @ 2.00GHz
cpu_profile=Intel Core i7-2635QM
cpus=4
memory=4096
acpi_oem=SONY
acpi_tab=VAIO
acpi_creator=INTL
disk_model=Intel SSD 320 Series 512GB
disk_serial=CVPR1234567890
disk_fw=4PC10362
nic_type=82545EM
mac=0013A9A1B2C3
oem_ver=Sony Corporation
oem_rev=1SVPCF123FX27512345678901
EOF
      ;;
    huawei-matebook-x-pro)
      cat <<'EOF'
label=Huawei MateBook X Pro (2018)
bios_vendor=HUAWEI
bios_version=1.18
bios_date=09/20/2019
bios_major=1
bios_minor=18
sys_vendor=HUAWEI
sys_product=MACHC-WAX9
sys_version=MACH-WAX9
sys_serial=ABCD12345678
sys_sku=MACHC-WAX9
sys_family=MateBook X Pro
sys_uuid=a6b7c8d9-e0f1-4a2b-83c4-5d6e7f8091a2
board_vendor=HUAWEI
board_product=MACHC-WAX9
board_version=1.0
board_serial=1234567890AB
proc_manufacturer=Intel(R) Corporation
proc_version=Intel(R) Core(TM) i7-8550U CPU @ 1.80GHz
cpu_profile=Intel Core i7-6700K
cpus=4
memory=4096
acpi_oem=HUAWEI
acpi_tab=MBXP
acpi_creator=INTL
disk_model=SAMSUNG MZVLB512HAJQ-00000
disk_serial=S3TNNA0M654321
disk_fw=EXA7301Q
nic_type=82545EM
mac=001882A1B2C3
oem_ver=HUAWEI
oem_rev=1SMACHC-WAX9ABCD12345678
EOF
      ;;
    xiaomi-mi-notebook-pro15)
      cat <<'EOF'
label=Xiaomi Mi Notebook Pro 15
bios_vendor=Xiaomi
bios_version=TM1613.106
bios_date=05/22/2018
bios_major=1
bios_minor=6
sys_vendor=XIAOMI
sys_product=TM1613
sys_version=Mi Notebook Pro
sys_serial=1234567890ABCD
sys_sku=TM1613
sys_family=Mi Notebook Pro
sys_uuid=b7c8d9e0-f1a2-4b3c-94d5-6e7f8091a2b3
board_vendor=XIAOMI
board_product=TM1613
board_version=1.0
board_serial=ABCD12345678
proc_manufacturer=Intel(R) Corporation
proc_version=Intel(R) Core(TM) i7-8550U CPU @ 1.80GHz
cpu_profile=Intel Core i7-6700K
cpus=4
memory=4096
acpi_oem=XIAOMI
acpi_tab=TM16
acpi_creator=INTL
disk_model=SAMSUNG MZVLW512HMJP-00000
disk_serial=S3T7NX0K123456
disk_fw=CXY7501Q
nic_type=82545EM
mac=64CC2EA1B2C3
oem_ver=XIAOMI
oem_rev=1STM16131234567890ABCD
EOF
      ;;
    gigabyte-aero15x)
      cat <<'EOF'
label=Gigabyte Aero 15X v8
bios_vendor=American Megatrends Inc.
bios_version=FB07
bios_date=06/12/2018
bios_major=1
bios_minor=7
sys_vendor=GIGABYTE
sys_product=AERO 15X v8
sys_version=1.0
sys_serial=GA1234567890
sys_sku=AERO15Xv8
sys_family=AERO
sys_uuid=c8d9e0f1-a2b3-4c4d-95e6-7f8091a2b3c4
board_vendor=GIGABYTE
board_product=AERO 15X v8
board_version=1.0
board_serial=MB1234567890
proc_manufacturer=Intel(R) Corporation
proc_version=Intel(R) Core(TM) i7-8750H CPU @ 2.20GHz
cpu_profile=Intel Core i7-6700K
cpus=6
memory=4096
acpi_oem=GBT
acpi_tab=AERO
acpi_creator=INTL
disk_model=Intel SSD 760p Series 512GB
disk_serial=BTNH1234567890
disk_fw=1000
nic_type=82545EM
mac=001A4DA1B2C3
oem_ver=GIGABYTE
oem_rev=1SAERO15Xv8GA1234567890
EOF
      ;;
    lg-gram-14z980)
      cat <<'EOF'
label=LG Gram 14Z980
bios_vendor=INSYDE Corp.
bios_version=G14Z980.110
bios_date=04/16/2018
bios_major=1
bios_minor=10
sys_vendor=LG Electronics
sys_product=14Z980-G.AA52C
sys_version=1.0
sys_serial=803NTAB12345
sys_sku=14Z980-G.AA52C
sys_family=gram
sys_uuid=d9e0f1a2-b3c4-4d5e-86f7-8091a2b3c4d5
board_vendor=LG Electronics
board_product=14Z980
board_version=1.0
board_serial=MB12345678
proc_manufacturer=Intel(R) Corporation
proc_version=Intel(R) Core(TM) i7-8550U CPU @ 1.80GHz
cpu_profile=Intel Core i7-6700K
cpus=4
memory=4096
acpi_oem=LG
acpi_tab=GRAM
acpi_creator=INTL
disk_model=SK hynix BC501 NVMe 512GB
disk_serial=HY1234567891
disk_fw=80003C00
nic_type=82545EM
mac=001E75A1B2C3
oem_ver=LG Electronics
oem_rev=1S14Z980803NTAB12345
EOF
      ;;
    fujitsu-lifebook-u938)
      cat <<'EOF'
label=Fujitsu LifeBook U938
bios_vendor=FUJITSU
bios_version=Version 2.17
bios_date=11/08/2019
bios_major=2
bios_minor=17
sys_vendor=FUJITSU
sys_product=LIFEBOOK U938
sys_version=1.0
sys_serial=R1234567
sys_sku=U938M0001DE
sys_family=LIFEBOOK
sys_uuid=e0f1a2b3-c4d5-4e6f-97a8-91a2b3c4d5e6
board_vendor=FUJITSU
board_product=LIFEBOOK U938
board_version=1.0
board_serial=MB123456
proc_manufacturer=Intel(R) Corporation
proc_version=Intel(R) Core(TM) i7-8550U CPU @ 1.80GHz
cpu_profile=Intel Core i7-6700K
cpus=4
memory=4096
acpi_oem=FUJ
acpi_tab=U938
acpi_creator=INTL
disk_model=SAMSUNG MZVLB512HAJQ-000L7
disk_serial=S3TNNA0M777777
disk_fw=EXA73D1Q
nic_type=82545EM
mac=001999A1B2C3
oem_ver=FUJITSU
oem_rev=1SLIFEBOOKU938R1234567
EOF
      ;;
    panasonic-letsnote-cfsv7)
      cat <<'EOF'
label=Panasonic Let's Note CF-SV7
bios_vendor=Panasonic Corporation
bios_version=V1.00L12
bios_date=07/10/2018
bios_major=1
bios_minor=0
sys_vendor=Panasonic Corporation
sys_product=CF-SV7
sys_version=CF-SV7HDAVS
sys_serial=7KTCA12345
sys_sku=CF-SV7HDAVS
sys_family=Let's Note
sys_uuid=f1a2b3c4-d5e6-4f70-88b9-a2b3c4d5e6f7
board_vendor=Panasonic Corporation
board_product=CF-SV7
board_version=1.0
board_serial=MB12345678
proc_manufacturer=Intel(R) Corporation
proc_version=Intel(R) Core(TM) i7-8550U CPU @ 1.80GHz
cpu_profile=Intel Core i7-6700K
cpus=4
memory=4096
acpi_oem=PANA
acpi_tab=CFSV
acpi_creator=INTL
disk_model=SAMSUNG MZVLB512HAJQ-00000
disk_serial=S3TNNA0M888888
disk_fw=EXA7301Q
nic_type=82545EM
mac=008045A1B2C3
oem_ver=Panasonic Corporation
oem_rev=1SCF-SV7HDAVS7KTCA12345
EOF
      ;;
    framework-laptop13)
      cat <<'EOF'
label=Framework Laptop 13 (2021)
bios_vendor=INSYDE Corp.
bios_version=03.07
bios_date=08/16/2021
bios_major=3
bios_minor=7
sys_vendor=Framework
sys_product=Laptop 13
sys_version=1.0
sys_serial=FRAM12345678
sys_sku=FRANBMCP06
sys_family=Framework Laptop
sys_uuid=a2b3c4d5-e6f7-4a81-99c0-b3c4d5e6f708
board_vendor=Framework
board_product=FRANBMCP06
board_version=1.0
board_serial=MBFR12345678
proc_manufacturer=Intel(R) Corporation
proc_version=Intel(R) Core(TM) i7-1165G7 CPU @ 2.80GHz
cpu_profile=Intel Core i7-6700K
cpus=4
memory=4096
acpi_oem=FRWK
acpi_tab=FW13
acpi_creator=INTL
disk_model=SAMSUNG MZVL2512HCJQ-00BL7
disk_serial=S6TNNX0T123456
disk_fw=8L2QGXA7
nic_type=82545EM
mac=001B21C1D2E3
oem_ver=Framework
oem_rev=1SLaptop13FRAM12345678
EOF
      ;;
    system76-lemur-pro)
      cat <<'EOF'
label=System76 Lemur Pro (lemp10)
bios_vendor=System76
bios_version=1.0.1
bios_date=05/10/2021
bios_major=1
bios_minor=1
sys_vendor=System76
sys_product=Lemur Pro
sys_version=lemp10
sys_serial=LEMP12345678
sys_sku=LEMP10
sys_family=Lemur Pro
sys_uuid=b3c4d5e6-f708-4b92-8ad1-c4d5e6f70819
board_vendor=System76
board_product=lemp10
board_version=1.0
board_serial=MBLEMP123456
proc_manufacturer=Intel(R) Corporation
proc_version=Intel(R) Core(TM) i7-1165G7 CPU @ 2.80GHz
cpu_profile=Intel Core i7-6700K
cpus=4
memory=4096
acpi_oem=S76
acpi_tab=LEMP
acpi_creator=INTL
disk_model=SAMSUNG MZVL2512HCJQ-00BL7
disk_serial=S6TNNX0T654321
disk_fw=8L2QGXA7
nic_type=82545EM
mac=001B21D1E2F3
oem_ver=System76
oem_rev=1SLemurProLEMP12345678
EOF
      ;;
    alienware-m15-r2)
      cat <<'EOF'
label=Alienware m15 R2
bios_vendor=Alienware
bios_version=1.6.2
bios_date=11/12/2019
bios_major=1
bios_minor=6
sys_vendor=Alienware
sys_product=Alienware m15 R2
sys_version=1.0
sys_serial=AW123456789
sys_sku=AWm15R2
sys_family=Alienware
sys_uuid=c4d5e6f7-0819-4c03-9be2-d5e6f708192a
board_vendor=Alienware
board_product=Alienware m15 R2
board_version=1.0
board_serial=MBALIEN12345
proc_manufacturer=Intel(R) Corporation
proc_version=Intel(R) Core(TM) i7-9750H CPU @ 2.60GHz
cpu_profile=Intel Core i7-6700K
cpus=6
memory=4096
acpi_oem=ALIEN
acpi_tab=M15R
acpi_creator=INTL
disk_model=SK hynix BC501 NVMe 512GB
disk_serial=HY1234567892
disk_fw=80003C00
nic_type=82545EM
mac=001422B1C2D3
oem_ver=Alienware
oem_rev=1SAlienwarem15R2AW123456789
EOF
      ;;
    dynabook-portege-x30lg)
      cat <<'EOF'
label=Dynabook Portege X30L-G
bios_vendor=Dynabook
bios_version=Version 1.40
bios_date=01/15/2020
bios_major=1
bios_minor=40
sys_vendor=Dynabook
sys_product=PORTEGE X30L-G
sys_version=PRT13A-00K001
sys_serial=8C123456D
sys_sku=PRT13A-00K001
sys_family=Portege
sys_uuid=d5e6f708-192a-4d13-8cf3-e6f708192a3b
board_vendor=Dynabook
board_product=PORTEGE X30L-G
board_version=1.0
board_serial=AB12345679
proc_manufacturer=Intel(R) Corporation
proc_version=Intel(R) Core(TM) i7-8565U CPU @ 1.80GHz
cpu_profile=Intel Core i7-6700K
cpus=4
memory=4096
acpi_oem=DYN
acpi_tab=X30L
acpi_creator=INTL
disk_model=TOSHIBA THNSN5512GPU7
disk_serial=785S12345679
disk_fw=57HA4101
nic_type=82545EM
mac=001E4CB1C2D3
oem_ver=Dynabook
oem_rev=1SPORTEGEX30L-G8C123456D
EOF
      ;;
    clevo-p650rs-g)
      cat <<'EOF'
label=Clevo P650RS-G
bios_vendor=American Megatrends Inc.
bios_version=1.05.05
bios_date=05/18/2017
bios_major=1
bios_minor=5
sys_vendor=Clevo
sys_product=P650RS-G
sys_version=1.0
sys_serial=P650RS123456
sys_sku=P650RS-G
sys_family=P650
sys_uuid=e6f70819-2a3b-4e24-9d04-f708192a3b4c
board_vendor=Clevo
board_product=P650RS-G
board_version=1.0
board_serial=MBP650123456
proc_manufacturer=Intel(R) Corporation
proc_version=Intel(R) Core(TM) i7-7700HQ CPU @ 2.80GHz
cpu_profile=Intel Core i7-6700K
cpus=4
memory=4096
acpi_oem=CLEVO
acpi_tab=P650
acpi_creator=INTL
disk_model=SAMSUNG MZVLW512HMJP-00000
disk_serial=S3T7NX0K987654
disk_fw=CXY7501Q
nic_type=82545EM
mac=0090F5A1B2C3
oem_ver=Clevo
oem_rev=1SP650RS-GP650RS123456
EOF
      ;;
    *)
      echo "error: unknown profile '$1'" >&2
      return 1
      ;;
  esac
}

load_profile() {
  local id="$1" k v req
  unset P
  declare -gA P=()
  while IFS='=' read -r k v; do
    [ -n "$k" ] || continue
    P["$k"]="$v"
  done < <(profile_blob "$id")
  P[cpus]="${P[cpus]:-2}"
  P[memory]="${P[memory]:-4096}"
  P[board_asset_tag]="${P[board_asset_tag]:-No Asset Tag}"
  P[board_loc_in_chass]="${P[board_loc_in_chass]:-Not Available}"
  P[board_type]="${P[board_type]:-10}"
  P[chassis_vendor]="${P[chassis_vendor]:-${P[sys_vendor]:-}}"
  P[chassis_type]="${P[chassis_type]:-10}"
  P[chassis_version]="${P[chassis_version]:-None}"
  P[chassis_serial]="${P[chassis_serial]:-${P[sys_serial]:-}}"
  P[chassis_asset_tag]="${P[chassis_asset_tag]:-No Asset Tag}"
  P[nic_type]="${P[nic_type]:-82545EM}"
  P[oem_ver]="${P[oem_ver]:-${P[sys_vendor]:-}}"
  P[oem_rev]="${P[oem_rev]:-1S${P[sys_product]:-}${P[sys_serial]:-}}"
  for req in label bios_vendor bios_version bios_date bios_major bios_minor \
             sys_vendor sys_product sys_version sys_serial sys_sku sys_family \
             sys_uuid board_vendor board_product board_version board_serial \
             proc_manufacturer proc_version cpu_profile acpi_oem acpi_tab \
             acpi_creator disk_model disk_serial disk_fw mac; do
    if [ -z "${P[$req]:-}" ]; then
      echo "error: profile '$id' is missing required key '$req'" >&2
      exit 1
    fi
  done
}

choose_profile() {
  local -a ids=() labels=()
  local i choice id total
  mapfile -t ids < <(profile_ids)
  for id in "${ids[@]}"; do
    load_profile "$id"
    labels+=("${P[label]}")
  done
  total=${#ids[@]}
  while true; do
    echo
    echo "Select laptop brand/model to spoof:"
    for i in "${!ids[@]}"; do
      if [ "${ids[$i]}" = "$DEFAULT_PROFILE" ]; then
        printf '  %2d) %s (current)\n' "$((i + 1))" "${labels[$i]}"
      else
        printf '  %2d) %s\n' "$((i + 1))" "${labels[$i]}"
      fi
    done
    echo "   0) Quit"
    if ! read -r -p "Choice: " choice; then echo; return 0; fi
    case "$choice" in
      0) echo "Aborted."; exit 0 ;;
      ''|*[!0-9]*) echo "Invalid choice."; continue ;;
    esac
    if [ "$choice" -ge 1 ] && [ "$choice" -le "$total" ]; then
      PROFILE_ID="${ids[$((choice - 1))]}"
      load_profile "$PROFILE_ID"
      return 0
    fi
    echo "Invalid choice."
  done
}

resolve_profile_arg() {
  local arg="$1" id lower_arg lower_label
  lower_arg="${arg,,}"
  while IFS= read -r id; do
    if [ "${id,,}" = "$lower_arg" ]; then
      PROFILE_ID="$id"
      load_profile "$PROFILE_ID"
      return 0
    fi
    load_profile "$id"
    lower_label="${P[label],,}"
    if [ "$lower_label" = "$lower_arg" ]; then
      PROFILE_ID="$id"
      load_profile "$PROFILE_ID"
      return 0
    fi
  done < <(profile_ids)
  echo "error: unknown laptop profile '$arg'" >&2
  echo "Use --list-profiles to see available profiles." >&2
  return 1
}

list_profiles() {
  local id
  while IFS= read -r id; do
    load_profile "$id"
    if [ "$id" = "$DEFAULT_PROFILE" ]; then
      printf '%-32s %s (current)\n' "$id" "${P[label]}"
    else
      printf '%-32s %s\n' "$id" "${P[label]}"
    fi
  done < <(profile_ids)
}

# Returns the host display's current resolution as WxH, or nothing on failure.
detect_host_resolution() {
  local res="" w h
  # KDE Plasma (Wayland or X11)
  if command -v kscreen-doctor >/dev/null 2>&1; then
    res=$(kscreen-doctor -o 2>/dev/null | sed -e 's/\x1b\[[0-9;]*m//g' | awk '
      /^Output:/ { Seen = 0 }
      /enabled/ { Seen = 1 }
      /Geometry:/ && Seen {
        for (i = 1; i <= NF; i++)
          if ($i ~ /^[0-9]+x[0-9]+$/) { print $i; exit }
      }')
  fi
  # X11
  if [ -z "$res" ] && command -v xrandr >/dev/null 2>&1; then
    res=$(xrandr --current 2>/dev/null | awk '/\*/ { print $1; exit }')
  fi
  # Sway / wlroots
  if [ -z "$res" ] && command -v swaymsg >/dev/null 2>&1; then
    local out
    out=$(swaymsg -t get_outputs -r 2>/dev/null | tr -d '\n')
    w=$(printf '%s' "$out" | grep -oE '"current_mode"[^}]*' | grep -oE '"width"[[:space:]]*:[[:space:]]*[0-9]+' | head -1 | grep -oE '[0-9]+$')
    h=$(printf '%s' "$out" | grep -oE '"current_mode"[^}]*' | grep -oE '"height"[[:space:]]*:[[:space:]]*[0-9]+' | head -1 | grep -oE '[0-9]+$')
    [ -n "$w" ] && [ -n "$h" ] && res="${w}x${h}"
  fi
  if [ -z "$res" ] && command -v wlr-randr >/dev/null 2>&1; then
    res=$(wlr-randr 2>/dev/null | awk '/current/ { print $1; exit }')
  fi
  # Fallback: DRM preferred mode of connected outputs
  if [ -z "$res" ]; then
    local f
    for f in /sys/class/drm/card*-*/modes; do
      [ -f "$f" ] || continue
      [ -s "$f" ] || continue
      res=$(head -1 "$f")
      [ -n "$res" ] && break
    done
  fi
  valid_res "$res" 2>/dev/null && printf '%s\n' "$res"
}

choose_resolution() {
  local i choice custom total host_res host_label
  total=${#RES_OPTIONS[@]}
  host_res=$(detect_host_resolution || true)
  host_label="Host resolution"
  [ -n "$host_res" ] && host_label="Host resolution ($host_res)"
  while true; do
    echo
    echo "Select display resolution:"
    for i in "${!RES_OPTIONS[@]}"; do
      printf '  %2d) %s\n' "$((i + 1))" "${RES_OPTIONS[$i]}"
    done
    printf '  %2d) %s\n' "$((total + 1))" "$host_label"
    printf '  %2d) Custom resolution\n' "$((total + 2))"
    printf '  %2d) Keep current (%s)\n' "$((total + 3))" "${RESOLUTION:-$DEFAULT_RES}"
    echo "   0) Quit"
    if ! read -r -p "Choice: " choice; then echo; return 0; fi
    case "$choice" in
      0) echo "Aborted."; exit 0 ;;
      ''|*[!0-9]*) echo "Invalid choice."; continue ;;
    esac
    if [ "$choice" -ge 1 ] && [ "$choice" -le "$total" ]; then
      RESOLUTION="${RES_OPTIONS[$((choice - 1))]%% *}"
      return 0
    elif [ "$choice" -eq "$((total + 1))" ]; then
      if [ -z "$host_res" ]; then
        echo "Could not detect host resolution."
        continue
      fi
      RESOLUTION="$host_res"
      return 0
    elif [ "$choice" -eq "$((total + 2))" ]; then
      if ! read -r -p "Enter resolution WxH (e.g. 1440x900): " custom; then echo; return 0; fi
      if valid_res "$custom"; then
        RESOLUTION="$custom"
        return 0
      fi
      echo "Invalid format; expected WIDTHxHEIGHT (e.g. 1280x720)."
    elif [ "$choice" -eq "$((total + 3))" ]; then
      return 0
    else
      echo "Invalid choice."
    fi
  done
}

format_capacity_mb() {
  awk -v m="${1:-0}" 'BEGIN {
    if (m % 1024 == 0) printf "%d GiB", m / 1024;
    else printf "%.2f GiB (%d MiB)", m / 1024, m;
  }'
}

choose_disk_size() {
  local -a labels=()
  local i choice custom vdi cap_mb cap_disp total
  DISK_KEEP=1
  DISK_GIB=""
  vdi=$(VBoxManage showvminfo "$VM" --machinereadable 2>/dev/null | sed -n 's/^"SATA-0-0"="\(.*\)"$/\1/p' || true)
  cap_mb=$(VBoxManage showmediuminfo "$vdi" 2>/dev/null | awk -F: '/^Capacity:/ { gsub(/[^0-9]/, "", $2); print $2 }' || true)
  cap_disp=$(format_capacity_mb "${cap_mb:-0}")
  labels=(
    "Keep current (${cap_disp}) - do not resize"
    "64 GiB"
    "128 GiB"
    "256 GiB"
    "512 GiB"
    "1024 GiB (1 TB)"
    "2048 GiB (2 TB)"
  )
  total=${#labels[@]}
  while true; do
    echo
    echo "Select disk size (current: ${cap_disp}; resize is growth-only, no shrink):"
    for i in "${!labels[@]}"; do
      printf '  %2d) %s\n' "$((i + 1))" "${labels[$i]}"
    done
    printf '  %2d) Custom size (GiB)\n' "$((total + 1))"
    echo "   0) Quit"
    if ! read -r -p "Choice: " choice; then echo; return 0; fi
    case "$choice" in
      0) echo "Aborted."; exit 0 ;;
      ''|*[!0-9]*) echo "Invalid choice."; continue ;;
    esac
    if [ "$choice" -eq 1 ]; then
      DISK_KEEP=1; DISK_GIB=""; return 0
    elif [ "$choice" -ge 2 ] && [ "$choice" -le "$total" ]; then
      case "$choice" in
        2) DISK_GIB=64 ;;
        3) DISK_GIB=128 ;;
        4) DISK_GIB=256 ;;
        5) DISK_GIB=512 ;;
        6) DISK_GIB=1024 ;;
        7) DISK_GIB=2048 ;;
      esac
      DISK_KEEP=0; return 0
    elif [ "$choice" -eq "$((total + 1))" ]; then
      if ! read -r -p "Enter disk size in GiB (1-2048): " custom; then echo; return 0; fi
      if [[ "$custom" =~ ^[0-9]+$ ]] && [ "$custom" -ge 1 ] && [ "$custom" -le 2048 ]; then
        DISK_GIB="$custom"; DISK_KEEP=0; return 0
      fi
      echo "Invalid size; enter an integer from 1 to 2048."
    else
      echo "Invalid choice."
    fi
  done
}

FORCE_MENU=0
while [ $# -gt 0 ]; do
  case "$1" in
    -v|--vm)
      [ $# -ge 2 ] || { echo "error: $1 requires a VM name" >&2; exit 2; }
      VM_ARG="$2"; shift 2 ;;
    --vm=*) VM_ARG="${1#*=}"; shift ;;
    -p|--profile|-b|--brand)
      [ $# -ge 2 ] || { echo "error: $1 requires a profile ID or label" >&2; exit 2; }
      PROFILE_ARG="$2"; shift 2 ;;
    --profile=*|--brand=*) PROFILE_ARG="${1#*=}"; shift ;;
    -l|--list-profiles) list_profiles; exit 0 ;;
    -r|--resolution)
      [ $# -ge 2 ] || { echo "error: $1 requires WxH or 'host'" >&2; exit 2; }
      RESOLUTION="$2"; shift 2 ;;
    --resolution=*)
      RESOLUTION="${1#*=}"; shift ;;
    -d|--disk-gib|--disk-size)
      [ $# -ge 2 ] || { echo "error: $1 requires a GiB value or 'keep'" >&2; exit 2; }
      DISK_ARG="$2"; shift 2 ;;
    --disk-gib=*|--disk-size=*|--disk=*)
      DISK_ARG="${1#*=}"; shift ;;
    -m|--menu) FORCE_MENU=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "error: unknown option: $1" >&2; usage >&2; exit 2 ;;
  esac
done

# --- Select the VirtualBox VM ---
if [ -n "$VM_ARG" ]; then
  VM="$VM_ARG"
  if ! VBoxManage showvminfo "$VM" >/dev/null 2>&1; then
    echo "error: VirtualBox VM not found: $VM" >&2
    exit 2
  fi
else
  mapfile -t ALL_VMS < <(detect_vms)
  if [ "${#ALL_VMS[@]}" -eq 0 ]; then
    echo "error: no VirtualBox VMs registered" >&2
    exit 1
  fi
  if [ -t 0 ]; then
    choose_vm
  elif [ "${#ALL_VMS[@]}" -eq 1 ]; then
    VM="${ALL_VMS[0]}"
  else
    echo "error: multiple VirtualBox VMs found; select one with -v NAME" >&2
    printf '  %s\n' "${ALL_VMS[@]}" >&2
    exit 2
  fi
fi
echo "Using VM: $VM"

# --- Select laptop spoof profile (between VM and resolution menus) ---
if [ -n "$PROFILE_ARG" ]; then
  resolve_profile_arg "$PROFILE_ARG"
elif [ -t 0 ] || [ "$FORCE_MENU" -eq 1 ]; then
  choose_profile
else
  PROFILE_ID="$DEFAULT_PROFILE"
fi
load_profile "$PROFILE_ID"
echo "Using laptop profile: ${P[label]} ($PROFILE_ID)"

if [ "${RESOLUTION,,}" = "host" ]; then
  RESOLUTION=$(detect_host_resolution) || { echo "error: could not detect host resolution" >&2; exit 2; }
  if [ -z "$RESOLUTION" ]; then echo "error: could not detect host resolution" >&2; exit 2; fi
  echo "Host resolution: $RESOLUTION"
fi
if [ -n "$RESOLUTION" ]; then
  valid_res "$RESOLUTION" || { echo "error: invalid resolution '$RESOLUTION' (expected WxH, e.g. 1280x720, or 'host')" >&2; exit 2; }
else
  RESOLUTION="$DEFAULT_RES"
  if [ "$FORCE_MENU" -eq 1 ] || [ -t 0 ]; then
    choose_resolution
  fi
fi
valid_res "$RESOLUTION" || { echo "error: invalid resolution '$RESOLUTION' (expected WxH, e.g. 1280x720)" >&2; exit 2; }
rw=$((10#${RESOLUTION%x*})); rh=$((10#${RESOLUTION#*x}))
if (( rw <= 0 || rh <= 0 || rw * rh * 4 > 128 * 1024 * 1024 )); then
  echo "error: resolution $RESOLUTION does not fit in 128 MB VRAM" >&2
  exit 2
fi

# --- Select disk size option (TUI menu at the end) ---
if [ -n "$DISK_ARG" ]; then
  case "${DISK_ARG,,}" in
    keep|none|no)
      DISK_KEEP=1; DISK_GIB="" ;;
    *)
      if [[ "$DISK_ARG" =~ ^[0-9]+$ ]] && [ "$DISK_ARG" -ge 1 ] && [ "$DISK_ARG" -le 2048 ]; then
        DISK_GIB="$DISK_ARG"; DISK_KEEP=0
      else
        echo "error: invalid disk size '$DISK_ARG' (use GiB 1-2048 or 'keep')" >&2
        exit 2
      fi
      ;;
  esac
elif [ -t 0 ] || [ "$FORCE_MENU" -eq 1 ]; then
  choose_disk_size
else
  # Default: keep the disk at whatever capacity it already has.
  DISK_KEEP=1
  DISK_GIB=""
fi

# --- CPU / chipset / firmware / devices ---
VBoxManage modifyvm "$VM" \
  --chipset=ich9 --firmware=efi \
  --cpu-profile="${P[cpu_profile]}" --cpus="${P[cpus]}" --cpu-hotplug=off \
  --memory="${P[memory]}" --vram=128 --monitor-count=1 --x86-hpet=on \
  --paravirt-provider=none --nested-hw-virt=off --accelerate-3d=off \
  --graphicscontroller=vboxsvga --hardware-uuid="${P[sys_uuid]}" \
  --nic1=nat --nic-type1="${P[nic_type]}" --cable-connected1=on --mac-address1="${P[mac]}" \
  --mouse=ps2 --keyboard=ps2 \
  --audio-controller=hda --audio-enabled=on --audio-in=on --audio-out=on \
  --usb-xhci=on --usb-ehci=on --usb-ohci=off --usb-card-reader=off \
  --clipboard-mode=disabled --clipboard-file-transfers=disabled --drag-and-drop=disabled \
  --rtc-use-utc=off --system-uuid-le=on \
  --boot1=disk --boot2=dvd --boot3=floppy --boot4=none \
  --firmware-logo-fade-in=off --firmware-logo-fade-out=off --firmware-logo-display-time=0

# --- SMBIOS / DMI (must live under /Devices/efi/0/Config for EFI firmware) ---
while IFS='|' read -r k v; do VBoxManage setextradata "$VM" "$EFI/$k" "$v"; done <<EOF
DmiBIOSVendor|${P[bios_vendor]}
DmiBIOSVersion|${P[bios_version]}
DmiBIOSReleaseDate|${P[bios_date]}
DmiBIOSReleaseMajor|${P[bios_major]}
DmiBIOSReleaseMinor|${P[bios_minor]}
DmiBIOSFirmwareMajor|${P[bios_major]}
DmiBIOSFirmwareMinor|${P[bios_minor]}
DmiSystemVendor|${P[sys_vendor]}
DmiSystemProduct|${P[sys_product]}
DmiSystemVersion|${P[sys_version]}
DmiSystemSerial|${P[sys_serial]}
DmiSystemSKU|${P[sys_sku]}
DmiSystemFamily|${P[sys_family]}
DmiSystemUuid|${P[sys_uuid]}
DmiBoardVendor|${P[board_vendor]}
DmiBoardProduct|${P[board_product]}
DmiBoardVersion|${P[board_version]}
DmiBoardSerial|${P[board_serial]}
DmiBoardAssetTag|${P[board_asset_tag]}
DmiBoardLocInChass|${P[board_loc_in_chass]}
DmiBoardBoardType|${P[board_type]}
DmiChassisVendor|${P[chassis_vendor]}
DmiChassisType|${P[chassis_type]}
DmiChassisVersion|${P[chassis_version]}
DmiChassisSerial|${P[chassis_serial]}
DmiChassisAssetTag|${P[chassis_asset_tag]}
DmiProcManufacturer|${P[proc_manufacturer]}
DmiProcVersion|${P[proc_version]}
DmiOEMVBoxVer|${P[oem_ver]}
DmiOEMVBoxRev|${P[oem_rev]}
EOF

# --- ACPI OEM IDs ---
VBoxManage setextradata "$VM" "$ACPI/AcpiOemId" "${P[acpi_oem]}"
VBoxManage setextradata "$VM" "$ACPI/AcpiOemTabId" "${P[acpi_tab]}"
VBoxManage setextradata "$VM" "$ACPI/AcpiCreatorId" "${P[acpi_creator]}"

# --- Display resolution (EFI GOP framebuffer; Windows Basic Display follows it) ---
# Register the mode in the firmware's VBE custom mode list so resolutions not in the
# built-in GOP table (e.g. 1366x768, 1360x768) work instead of falling back to 1024x768.
VBoxManage setextradata "$VM" "CustomVideoMode1" "${RESOLUTION}x32"
for i in $(seq 2 16); do VBoxManage setextradata "$VM" "CustomVideoMode$i"; done
VBoxManage setextradata "$VM" "$EFI/GraphicsResolution" "$RESOLUTION"

# --- SATA disk identity ---
VBoxManage setextradata "$VM" "$AHCI/SerialNumber" "${P[disk_serial]}"
VBoxManage setextradata "$VM" "$AHCI/ModelNumber" "${P[disk_model]}"
VBoxManage setextradata "$VM" "$AHCI/FirmwareRevision" "${P[disk_fw]}"

# --- Disk: sparse VDI, report as SSD, no unattended ISO attached ---
VDI=$(VBoxManage showvminfo "$VM" --machinereadable 2>/dev/null | sed -n 's/^"SATA-0-0"="\(.*\)"$/\1/p' || true)
if [ -z "$VDI" ] || [ ! -f "$VDI" ]; then
  echo "error: could not find SATA port 0 hard disk for VM '$VM'" >&2
  exit 1
fi
VBoxManage storageattach "$VM" --storagectl=SATA --port=1 --device=0 --medium=emptydrive 2>/dev/null || true
cap=$(VBoxManage showmediuminfo "$VDI" 2>/dev/null | awk -F: '/^Capacity:/ { gsub(/[^0-9]/, "", $2); print $2 }')
cap_disp=$(format_capacity_mb "${cap:-0}")
if [ "${DISK_KEEP:-0}" -eq 1 ] || [ -z "${DISK_GIB:-}" ]; then
  echo "Disk: keeping current capacity (${cap_disp})."
else
  target_mb=$(( DISK_GIB * 1024 ))
  if [ -n "$cap" ] && [ "$cap" -lt "$target_mb" ]; then
    echo "Disk: resizing from ${cap_disp} to ${DISK_GIB} GiB..."
    VBoxManage modifymedium "$VDI" --resize="$target_mb"
  elif [ -n "$cap" ] && [ "$cap" -eq "$target_mb" ]; then
    echo "Disk: already ${cap_disp}; leaving unchanged."
  else
    echo "Disk: current capacity (${cap_disp}) is already larger than ${DISK_GIB} GiB; not shrinking."
  fi
fi
VBoxManage storageattach "$VM" --storagectl=SATA --port=0 --device=0 --type=hdd --medium="$VDI" --nonrotational=on

echo "Done: '$VM' spoofed as ${P[label]}, resolution $RESOLUTION."
