# Why this cannot go to a foundry

**Manufacturing status: HOLD.** No foundry archive was made, on purpose.

| # | Missing | Needed from | Effect |
|---|---|---|---|
| 1 | An open shuttle call and a Silicon Number. Shuttle IX: number requests closed 24 Sep 2026, final GDS 16 Nov 2026 (c2s.gov.in, read 28 Dec 2026) | ChipIN / SCL | no submission route |
| 2 | Proof that the applicant is a C2S participating institution | applicant | not eligible to submit |
| 3 | SCL kit: technology file, cells, timing corners, I/O and ESD cells, RC tables, DRC, LVS and antenna decks | SCL, under its terms | no mapping, no layout, no sign-off |
| 4 | SRAM macros 2048 × 32 with approved views | SCL or approved IP | die size unknown; the design uses a model |
| 5 | Clock gate, clock mux and synchroniser cells picked from the kit | engineer with the kit | `rtl/tech_cells.v` is a model |
| 6 | Scan chains, test patterns, coverage numbers | DFT engineer | production test impossible |
| 7 | Pad ring, seal ring, package and bonding plan | engineer with the kit | no chip outline |
| 8 | Timing in SCL cells, all corners and modes, with real SRAM data. The public-library study meets 50 MHz with 2.07 ns to spare, which says little about another process | kit | speed in SCL unknown |
| 9 | Independent human review | qualified reviewers | an AI-run flow approves nothing |

Submission items listed by ChipIN for Shuttle IX, as a checklist for the next call (confirm again then): design tapeout form, process information sheet, GDSII only,
origin at (0,0) including seal ring, 0.005 µm grid, die 2×2 to 5×5 mm, at most 100 pins, seal ring grounded, pads tied to top metal, dummy fill,
clean DRC, density and antenna reports, stream-out log, list of legal layers, list of third-party IP approved by SCL beforehand, top cell named by the Silicon Number,
file name `silicon-number_date_version.gds`, byte count with cksum, MD5, package GDS and bonding sheet. **None of these exists yet.**
