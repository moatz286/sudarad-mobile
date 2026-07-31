#!/usr/bin/env bash
# Generates synthetic DICOM test studies with DCMTK's dump2dcm + dcmconv, for
# exercising the sudarad-mobile DICOM listener (DicomListenerPlugin.kt)
# without a physical scanner. See README.md for full usage instructions.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OUT_DIR="$SCRIPT_DIR/studies"

for tool in dump2dcm dcmconv; do
  command -v "$tool" >/dev/null 2>&1 || {
    echo "error: '$tool' not found. Install DCMTK first (see README.md)." >&2
    exit 1
  }
done

rm -rf "$OUT_DIR"
mkdir -p "$OUT_DIR"

# Arbitrary test-only UID root (not a registered org root), just needs to be
# unique per generated instance for this script's purposes. Uses nanosecond
# timestamp + $RANDOM per call rather than an incrementing counter, since a
# counter mutated inside new_uid() wouldn't survive command substitution
# (each "$(new_uid)" call runs in its own subshell).
uid_root="1.2.826.0.1.3680043.10.1000.$$"
new_uid() {
  echo "${uid_root}.$(date +%s%N).${RANDOM}"
}

# Builds one .dcm file via dump2dcm (dataset only) + dcmconv (adds a proper
# Part10 file meta header/preamble, computed from the dataset's SOP class/
# instance UIDs). Args: outfile patientName patientId accession studyUID
# seriesUID sopUID instanceNumber
build_instance() {
  local outfile="$1" patient_name="$2" patient_id="$3" accession="$4"
  local study_uid="$5" series_uid="$6" sop_uid="$7" instance_number="$8"

  local work_dir
  work_dir="$(mktemp -d)"

  # 16x16 8-bit grayscale pixel data. Contents are irrelevant for this test -
  # it only needs to be valid, well-formed PixelData bytes.
  head -c 256 /dev/urandom > "$work_dir/pixels.raw"

  cat > "$work_dir/dump.txt" <<EOF
(0008,0016) UI [1.2.840.10008.5.1.4.1.1.7]         # SOPClassUID: Secondary Capture
(0008,0018) UI [$sop_uid]                          # SOPInstanceUID
(0008,0050) SH [$accession]                        # AccessionNumber
(0008,0060) CS [CT]                                # Modality
(0010,0010) PN [$patient_name]                     # PatientName
(0010,0020) LO [$patient_id]                       # PatientID
(0020,000d) UI [$study_uid]                        # StudyInstanceUID
(0020,000e) UI [$series_uid]                       # SeriesInstanceUID
(0020,0011) IS [1]                                 # SeriesNumber
(0020,0013) IS [$instance_number]                  # InstanceNumber
(0028,0002) US 1                                   # SamplesPerPixel
(0028,0004) CS [MONOCHROME2]                       # PhotometricInterpretation
(0028,0010) US 16                                  # Rows
(0028,0011) US 16                                  # Columns
(0028,0100) US 8                                   # BitsAllocated
(0028,0101) US 8                                   # BitsStored
(0028,0102) US 7                                   # HighBit
(0028,0103) US 0                                   # PixelRepresentation
(7fe0,0010) OB =$work_dir/pixels.raw               # PixelData
EOF

  dump2dcm "$work_dir/dump.txt" "$work_dir/dataset.dcm" >/dev/null
  dcmconv --write-xfer-little "$work_dir/dataset.dcm" "$outfile" >/dev/null

  rm -rf "$work_dir"
}

echo "Generating synthetic test studies in $OUT_DIR ..."

# --- Scenario 1: matched ----------------------------------------------------
# Edit the PatientID/AccessionNumber below to match an existing *pending*
# study request in your backend, to exercise the auto-match path
# (dicom_listener_provider.dart's _attemptAutoMatch -> "Matched" state).
mkdir -p "$OUT_DIR/matched"
study_uid="$(new_uid)"; series_uid="$(new_uid)"; sop_uid="$(new_uid)"
build_instance "$OUT_DIR/matched/instance1.dcm" \
  "Matched^Test^Patient" "DCMTKMATCH002" "ACC-WJ9C3T4L" \
  "$study_uid" "$series_uid" "$sop_uid" 1

# --- Scenario 2: unmatched ---------------------------------------------------
# Random IDs that won't match any study request - stays "Ready" for manual
# "Link & Upload".
mkdir -p "$OUT_DIR/unmatched"
study_uid="$(new_uid)"; series_uid="$(new_uid)"; sop_uid="$(new_uid)"
stamp="$(date +%s)"
build_instance "$OUT_DIR/unmatched/instance1.dcm" \
  "Unmatched^Test^Patient" "NOMATCH$stamp" "NOMATCH$stamp" \
  "$study_uid" "$series_uid" "$sop_uid" 1

# --- Scenario 3: multi_instance ----------------------------------------------
# 5 instances sharing one Study/SeriesInstanceUID but distinct
# SOPInstanceUIDs, to exercise per-study file grouping and the
# TRANSFER_COMPLETE fileCount aggregation.
mkdir -p "$OUT_DIR/multi_instance"
study_uid="$(new_uid)"; series_uid="$(new_uid)"
for i in $(seq 1 5); do
  sop_uid="$(new_uid)"
  build_instance "$OUT_DIR/multi_instance/instance$i.dcm" \
    "Multi^Instance^Patient" "MULTI001" "MULTIACC001" \
    "$study_uid" "$series_uid" "$sop_uid" "$i"
done

echo "Done. Generated:"
find "$OUT_DIR" -name '*.dcm' | sort
echo
echo "Sanity-check any file with: dcmdump $OUT_DIR/unmatched/instance1.dcm"
