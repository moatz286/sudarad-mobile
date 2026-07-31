# Testing the DICOM listener with DCMTK (no physical scanner needed)

The app's DICOM receiver (`android/app/src/main/kotlin/io/sudarad/app/DicomListenerPlugin.kt`)
is a custom, from-scratch DIMSE SCP - it's not backed by any DICOM library. It
accepts C-ECHO and C-STORE from any calling AE title, on any transfer syntax,
unconditionally. That means DCMTK's standard command-line tools (`echoscu`,
`storescu`) can stand in for a real scanner/modality with no special
configuration.

## 1. Install DCMTK

```bash
# Debian/Ubuntu
sudo apt-get install dcmtk

# macOS
brew install dcmtk
```

Verify: `echoscu --version`.

### Windows

There's no need to port these scripts to PowerShell - use **WSL2** and run
them completely unchanged:

1. `wsl --install` if you don't already have WSL2/Ubuntu set up.
2. Inside the WSL2 Ubuntu shell: `sudo apt-get update && sudo apt-get install -y dcmtk`.
3. The repo is reachable from WSL2 at `/mnt/c/Users/<you>/.../sudarad-mobile`
   (or clone a copy inside the WSL2 filesystem instead, if you prefer). `cd`
   into `scripts/dicom_test` there and run the scripts exactly as documented
   below.

WSL2's default (NAT) networking routes outbound connections - which is all
`echoscu`/`storescu` ever make, acting as the client - through whatever
network path the Windows host is using, so no special WSL networking setup
should be required. If a connection can't reach the tablet from inside WSL2
but the same IP is pingable from a plain Windows terminal, check Windows
Firewall isn't blocking WSL2's outbound traffic; as a further fallback, WSL2's
"mirrored" networking mode (Windows 11 22H2+, set `networkingMode=mirrored`
in `.wslconfig`) gives WSL2 direct visibility into the host's network
interfaces.

## 2. Network setup

**This must be a wired connection to the tablet - WiFi will not work.** The
app only recognizes a USB-C-to-Ethernet adapter as its network interface (see
`android/app/src/main/kotlin/io/sudarad/app/EthernetPlugin.kt`, which scans
for interfaces named `eth*`/`usb*`/`enp*`/`rndis*` and has no WiFi fallback) -
this is what the Direct Receive screen's "Start Listening" button is gated
on, so the tablet needs a live Ethernet link no matter what.

- **If your test machine has an Ethernet port**: connect it directly to the
  tablet's USB-C-Ethernet adapter - either a direct cable between two
  USB-Ethernet adapters, or both plugged into the same switch/hub - and
  confirm both devices get an IP on the same subnet.
- **If your test machine only has WiFi (e.g. most Windows laptops)**: keep
  the tablet's USB-C-Ethernet adapter plugged in, but connect it to a
  router/switch's **LAN port** instead of directly to your machine, and
  connect your machine to that same router over **WiFi**. The tablet still
  has the wired link it needs; your machine reaches its IP through the
  router's WiFi↔LAN bridge. Confirm first with a plain `ping <tablet-ip>`
  from your machine before running any DCMTK tool. If that fails despite
  both devices showing as connected, check the router for **AP/client
  isolation** (common on guest networks, blocks WiFi clients from reaching
  wired LAN clients) and disable it.

## 3. Start the listener on the tablet

Open the **Direct Receive** screen in the app
(`lib/features/technician/direct_receive/direct_receive_screen.dart`). It
shows:
- **AE Title**: `SUDARAD_TABLET`
- **Tablet IP**: from the Ethernet adapter
- **Port**: `11112`

Tap **Start Listening**.

## 4. Generate synthetic test studies

```bash
./generate_test_studies.sh
```

This uses `dump2dcm` + `dcmconv` to synthesize valid single-frame DICOM files
from scratch (no external sample images or downloads needed), into
`studies/`:

- `studies/matched/` - 1 file, `PatientID` hardcoded to `DCMTKMATCH001`.
  **Edit that value in `generate_test_studies.sh`** to match the Patient ID
  of an existing *pending* study request in your backend before running (the
  match API matches `patientId` exactly), to exercise the auto-match path
  (`dicom_listener_provider.dart`'s `_attemptAutoMatch` -> "Matched" state).
- `studies/unmatched/` - 1 file with random IDs that won't match anything;
  status stays "Ready" for manual "Link & Upload".
- `studies/multi_instance/` - 5 files sharing one Study/SeriesInstanceUID but
  distinct SOPInstanceUIDs, to exercise the per-study file-count aggregation
  (`dicom_listener_provider.dart:136-144`).

Sanity-check any generated file before sending it:

```bash
dcmdump studies/unmatched/instance1.dcm
```

## 5. Send to the tablet

First confirm reachability with a C-ECHO:

```bash
./send_study.sh echo <tablet-ip>
```

Then send a study:

```bash
./send_study.sh send <tablet-ip> studies/matched
./send_study.sh send <tablet-ip> studies/unmatched
./send_study.sh send <tablet-ip> studies/multi_instance
```

Watch the "Incoming studies" list on the Direct Receive screen: a tile should
appear, move from "Receiving" to "Ready" or "Matched", and then "Link &
Upload" should drive it through the upload queue
(`lib/core/services/upload_service.dart`'s chunked upload pipeline) to the
backend.

## 6. Extra edge cases worth trying

The SCP's PDV/association handling is hand-written, so a few things are worth
stress-testing beyond the happy path:

- **Fragmented PDVs**: force a small max PDU size so files split across many
  network fragments -
  `./send_study.sh send <tablet-ip> studies/multi_instance --max-pdu 4096`.
- **Larger transfers**: regenerate a scenario with bigger `Rows`/`Columns`
  (edit `generate_test_studies.sh`, e.g. 512x512) to push a bigger file
  through both the SCP and the chunked upload path.
- **Back-to-back associations**: run `send_study.sh send` twice in a row
  against two different scenario folders, to confirm the listener's
  per-association state resets cleanly between transfers.

## Troubleshooting

- `echoscu`/`storescu` hang or time out: usually a network/reachability
  issue, not a DICOM one - confirm the tablet IP with `ping <tablet-ip>` over
  the Ethernet link first.
- `storescu` reports association rejected: shouldn't happen given the
  listener accepts any calling AE title and transfer syntax, but if it does,
  double check the `-aec SUDARAD_TABLET` value matches what's shown on the
  Direct Receive screen (it's hardcoded app-side, so this should never
  drift).
