# Colony Analysis Macro for ImageJ/Fiji

A comprehensive batch analysis macro for automated bacterial colony segmentation, measurement, and quantification from time-series microscopy images.

## Overview

This ImageJ/Fiji macro automates the process of:
- Loading TIF image sequences
- Defining a crop region of interest (ROI)
- Segmenting bacterial colonies using thresholding and watershed algorithms
- Measuring colony and background intensities across all images
- Exporting ROIs, measurements, and analysis summaries

## Features

### Version 2 (Enhanced - `colony_analysis_v2.ijm`)

- **Batch Processing**: Analyze entire TIF sequences automatically
- **Multi-Stack Support**: Handle both single images and image stacks
- **Robust Segmentation Pipeline**:
  - Optional rolling-ball background subtraction
  - Otsu thresholding with manual adjustment option
  - Automatic watershed for colony separation
- **Interactive ROI Curation**: Review and manually edit detected colonies
- **Background Measurement**: Define agar background ROI for normalization
- **Validation**: Automatic overlap detection between background and colony ROIs
- **Error Handling**: Resume capability for interrupted runs
- **Progress Tracking**: Real-time progress with time estimates
- **Comprehensive Output**:
  - ROI sets (.zip format)
  - Measurement CSVs (one per image)
  - Analysis parameters log
  - Processing summary with timestamps
  - Overlay preview images
  - Error logs (if any failures occur)

### Version 1 (Legacy - `legacy/colony_analysis.ijm`)

The original version featuring:
- Single image segmentation and measurement
- Two background methods: "Agar ROI" and "Rolling-ball"
- Multi Measure functionality
- ROI and CSV export

## Installation

1. Copy `colony_analysis_v2.ijm` to your Fiji macros folder:
   - macOS: `/Applications/Fiji.app/macros/`
   - Windows: `C:\Program Files\Fiji.app\macros\`
   - Linux: `/path/to/Fiji.app/macros/`

2. Restart Fiji or run `Plugins > Macros > Install...` and select the macro file

3. The macro will be available as `Batch Colony Analysis [F1]` (press F1 to run)

## Usage

### Quick Start

1. **Prepare your data**: Place all TIF files in a single folder
2. **Run the macro**: Press `F1` or run from `Plugins > Macros`
3. **Select folder**: Choose the folder containing your TIF files
4. **Draw crop ROI**: Define the analysis region (applied to all images)
5. **Segmentation**: Adjust threshold and particle analysis parameters
6. **Curate ROIs**: Review and edit detected colonies
7. **Draw background ROI**: Define agar background region
8. **Batch measurement**: Automatic processing of all images

### Workflow Details

#### Step 1: File Selection
- Select a folder containing your TIF image sequence
- Files are automatically detected and sorted
- Option to save results to a different output folder

#### Step 2: Crop ROI
- Draw a rectangular ROI on the first image
- This crop region is applied to all subsequent images
- Crop ROI is saved for reproducibility

#### Step 3: Segmentation
- **Rolling-ball background subtraction** (optional): Corrects uneven illumination
  - Recommended radius: 50 pixels (adjust based on image size)
- **Thresholding**: Otsu method applied automatically
  - Option to manually adjust threshold if needed
- **Watershed**: Automatically separates touching colonies
- **Analyze Particles**: Detect colonies based on size/circularity filters
  - Iterative refinement allowed

#### Step 4: ROI Curation
- Review detected colonies in ROI Manager
- Add, delete, or edit ROIs as needed
- Colonies are automatically numbered (COL_00001, COL_00002, etc.)

#### Step 5: Background ROI
- Draw a background region on the agar (no colonies)
- Named as `000_BACKGROUND`
- Automatic overlap validation with colony ROIs

#### Step 6: Batch Measurement
- All images are processed with the same ROI set
- Mean intensity measured for each colony and background
- Results saved as individual CSV files per image

### Output Files

All files are saved to the output folder with a common basename:

- `*_crop_ROI.roi` - Rectangular crop region
- `*_ROIs.zip` - Complete ROI set (colonies + background)
- `*_ROIs_overlay.png` - Visual preview with labeled ROIs
- `*_analysis_parameters.txt` - Complete analysis settings
- `*_measurements.csv` - Measurements for first image
- `*_measurements_*.csv` - Measurements for subsequent images
- `*_summary.csv` - Overview of all processed files
- `*_errors.txt` - Error log (if any failures occurred)

### CSV Output Format

Measurement CSVs contain:
- **Columns**: `Slice`, `Label`, `Mean_000_BACKGROUND`, `Mean_COL_00001`, `Mean_COL_00002`, ...
- **Rows**: One per image slice (or frame)
- **Values**: Mean intensity for each ROI (6 decimal places)

## Tips and Best Practices

### Image Preparation
- Use consistent imaging conditions across time series
- Ensure adequate contrast between colonies and agar
- Avoid overexposure or underexposure

### Segmentation
- If colonies are touching, watershed usually separates them
- For uneven illumination, enable rolling-ball background subtraction
- Adjust particle size filters to exclude debris or merged colonies

### ROI Validation
- Always review the overlay preview image
- Check for overlap warnings - overlapping ROIs may contaminate measurements
- Remove edge colonies that are partially cropped

### Batch Processing
- Use "resume" mode to skip already processed files
- Monitor the Log window for progress and errors
- Large image sequences may take considerable time

## Requirements

- **Software**: Fiji (ImageJ 1.53c or later recommended)
- **Input format**: TIF or TIFF files
- **Image type**: 8-bit or 16-bit grayscale (auto-converted to 8-bit for segmentation)
- **Naming convention**: Files should sort alphabetically in desired order

## Troubleshooting

### No ROIs detected
- Check threshold settings - colonies should appear white on black
- Adjust Analyze Particles size/circularity filters
- Try enabling rolling-ball background subtraction

### Background ROI overlap warning
- Redraw background ROI to avoid colony regions
- Consider using a smaller background region
- Overlap may introduce bias in background measurements

### CSV files missing or incomplete
- Check the error log file for processing failures
- Ensure all TIF files are readable and not corrupted
- Verify sufficient disk space for output files

### Memory issues with large stacks
- Close unnecessary images before running
- Increase Fiji memory allocation: `Edit > Options > Memory & Threads`
- Process smaller batches if needed

## Version History

- **v2** (2025-11-11): Enhanced batch processing with resume capability, error handling, progress tracking, and comprehensive logging
- **v1** (legacy): Original single-image segmentation and measurement tool

## Citation

If you use this macro in your research, please cite:

```
Colony Analysis Macro for ImageJ/Fiji
https://github.com/[your-username]/[repo-name]
```

## License

This macro is provided as-is for research and educational purposes.

## Support

For issues, questions, or feature requests, please open an issue on GitHub or contact the maintainer.

---

**Author**: [Your Name]
**Last Updated**: 2025-11-17
