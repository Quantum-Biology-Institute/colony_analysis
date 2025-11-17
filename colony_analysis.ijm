// ===== Comprehensive Batch Colony Analysis (Enhanced) =====
// Features: Crop -> Segment -> Validate -> Multi Measure All Stacks
// With parameter logging, error handling, progress tracking, and summary generation

macro "Batch Colony Analysis [F1]" {

    // ---------- Helper Functions ----------
    function latestMaskTitle() {
        list = getList("image.titles"); t = "";
        for (i=0; i<list.length; i++)
            if (indexOf(toLowerCase(list[i]), "mask") >= 0) t = list[i];
        return t;
    }

    function closeAllMasks() {
        list = getList("image.titles");
        for (i=0; i<list.length; i++)
            if (indexOf(toLowerCase(list[i]), "mask") >= 0) {
                selectWindow(list[i]);
                close();
            }
    }

    function recoverROIsFromMask() {
        t = latestMaskTitle();
        if (t == "") return false;
        selectWindow(t);
        run("Analyze Particles...", "size=0-1000000000000 circularity=0.00-1.00 add show=Nothing");
        return roiManager("count") > 0;
    }

    function pad5(n) {
        if(n<10) return "0000"+n;
        if(n<100) return "000"+n;
        if(n<1000) return "00"+n;
        if(n<10000) return "0"+n;
        return ""+n;
    }

    function selectAllROIs_Strict(stage) {
        n = roiManager("count");
        if(n<=0) {
            showMessage("No ROIs","ROI Manager is empty at: "+stage);
            exit("No ROIs at "+stage);
        }
        idx = newArray(n);
        for(i=0; i<n; i++) idx[i]=i;
        roiManager("Select", idx);
    }

    function stripExt(name) {
        L = lengthOf(name); dot = -1;
        for (k=L-1; k>=0; k--) {
            ch = substring(name,k,k+1);
            if (ch==".") { dot=k; break; }
        }
        if (dot>0) return substring(name,0,dot);
        return name;
    }

    function sanitizeBase(h) {
        L = lengthOf(h); out = ""; lastUnd = false;
        for (i=0; i<L; i++) {
            ch = substring(h,i,i+1);
            isAlnum = ( (ch>="0" && ch<="9") || (ch>="A" && ch<="Z") || (ch>="a" && ch<="z") );
            if (isAlnum) { out = out + ch; lastUnd=false; }
            else { if (!lastUnd) { out = out + "_"; lastUnd=true; } }
        }
        while (startsWith(out,"_")) out = substring(out,1,lengthOf(out));
        while (endsWith(out,"_")) out = substring(out,0,lengthOf(out)-1);
        return out;
    }

    // Fix column naming: ensure Mean_000_BACKGROUND format (underscores only)
    function renameResultsColumnsToUnderscore(names) {
        if (!isOpen("Results")) return;
        selectWindow("Results");
        heads = Table.headings;
        cols = split(heads, "\t");

        for (i=0; i<cols.length; i++) {
            h = cols[i];
            if (h=="" || h=="Slice" || h=="Label" || h=="Time" || h==" ") continue;

            len = lengthOf(h);
            j = len - 1;

            // Find where digits start at end
            while (j>=0) {
                ch = substring(h, j, j+1);
                if (ch>="0" && ch<="9") j--;
                else break;
            }

            // Extract numeric suffix
            if (j < len-1) {
                numStr = substring(h, j+1, len);
                idx = parseInt(numStr);

                // Map to ROI names array (1-indexed -> 0-indexed)
                if (idx>=1 && idx<=names.length) {
                    base = substring(h, 0, j+1);
                    // Remove trailing space or parenthesis
                    if (endsWith(base, " ")) base = substring(base, 0, lengthOf(base)-1);
                    if (endsWith(base, "(")) base = substring(base, 0, lengthOf(base)-1);
                    base = sanitizeBase(base);
                    newName = base + "_" + names[idx-1];
                    if (newName != h) Table.renameColumn(h, newName);
                }
            }
        }
        Table.update;
    }

    // Detect TIF sequence in folder (flexible naming)
    function findTifSequence(dir) {
        allFiles = getFileList(dir);
        tifList = newArray(0);

        for (i=0; i<allFiles.length; i++) {
            if (endsWith(toLowerCase(allFiles[i]), ".tif") || endsWith(toLowerCase(allFiles[i]), ".tiff")) {
                tifList = Array.concat(tifList, allFiles[i]);
            }
        }

        if (tifList.length == 0) {
            exit("No .tif files found in selected folder.");
        }

        Array.sort(tifList);
        return tifList;
    }

    // Check for ROI overlaps (validation)
    function checkROIOverlap(bgIndex, nTotal) {
        overlaps = newArray(0);
        roiManager("Select", bgIndex);
        Roi.getBounds(bgX, bgY, bgW, bgH);

        for (i=0; i<nTotal; i++) {
            if (i == bgIndex) continue;
            roiManager("Select", i);
            Roi.getBounds(colX, colY, colW, colH);

            // Simple bounding box overlap check
            if (!(colX > bgX+bgW || colX+colW < bgX || colY > bgY+bgH || colY+colH < bgY)) {
                overlaps = Array.concat(overlaps, i);
            }
        }
        return overlaps;
    }

    // Get timestamp
    function getTimestamp() {
        getDateAndTime(year, month, dayOfWeek, dayOfMonth, hour, minute, second, msec);
        month = month + 1;
        if (month<10) month = "0"+month;
        if (dayOfMonth<10) dayOfMonth = "0"+dayOfMonth;
        if (hour<10) hour = "0"+hour;
        if (minute<10) minute = "0"+minute;
        if (second<10) second = "0"+second;
        return ""+year+"-"+month+"-"+dayOfMonth+" "+hour+":"+minute+":"+second;
    }

    // Check if file exists
    function fileExists(path) {
        if (File.exists(path)) return true;
        return false;
    }

    // ---------- 0) Setup ----------
    run("ROI Manager...");
    roiManager("reset");
    run("Clear Results");
    setBatchMode(false);

    // ---------- Welcome/Instructions ----------
    Dialog.create("Batch Colony Analysis - Welcome");
    Dialog.addMessage("=== BATCH COLONY ANALYSIS ===\n");
    Dialog.addMessage("This macro will:");
    Dialog.addMessage("  1. Load a sequence of TIF files from a folder");
    Dialog.addMessage("  2. Draw a crop ROI (applied to all images)");
    Dialog.addMessage("  3. Segment colonies on the first image");
    Dialog.addMessage("  4. Measure all images with the same ROIs");
    Dialog.addMessage("  5. Save ROIs, measurements (CSVs), and summary\n");
    Dialog.addMessage("Next: Select folder containing your TIF files.");
    Dialog.addMessage("(Results will be saved in the same folder by default)\n");
    Dialog.addCheckbox("Ready to begin", true);
    Dialog.show();
    if (!Dialog.getCheckbox()) exit("User cancelled.");

    // ---------- 1) Select Input Folder and Detect Files ----------
    showMessage("Select Working Folder",
        "Please select the folder containing your TIF files.\n\n" +
        "Results will be saved here by default.\n" +
        "(Original TIF files will NOT be modified)");
    inputDir = getDirectory("Select folder containing TIF files");
    if (inputDir == "") exit("No folder selected.");

    tifFiles = findTifSequence(inputDir);
    print("\\Clear");
    print("=== Batch Colony Analysis ===");
    print("Started: " + getTimestamp());
    print("Input folder: " + inputDir);
    print("Found " + tifFiles.length + " TIF files:");
    for (i=0; i<tifFiles.length; i++) {
        print("  " + (i+1) + ". " + tifFiles[i]);
    }

    Dialog.create("Confirm File List");
    Dialog.addMessage("Found " + tifFiles.length + " TIF files (see Log window).");
    Dialog.addMessage("First file will be used for segmentation.\n");
    Dialog.addMessage("Output will be saved to INPUT folder by default.");
    Dialog.addCheckbox("Save to DIFFERENT output folder", false);
    Dialog.addChoice("Proceed?", newArray("Yes", "No"), "Yes");
    Dialog.show();
    useDifferentOutput = Dialog.getCheckbox();
    if (Dialog.getChoice() == "No") exit("User cancelled.");

    firstFile = tifFiles[0];
    baseName = stripExt(firstFile);

    // ---------- 2) Output Folder Selection ----------
    if (useDifferentOutput) {
        showMessage("Select OUTPUT Folder",
            "Please select the folder where results will be saved.\n\n" +
            "Output files:\n" +
            "  - ROI files (.zip, .roi)\n" +
            "  - Measurement CSVs\n" +
            "  - Summary and parameter logs");
        outDir = getDirectory("Select OUTPUT folder (where to save results)");
        if (outDir == "") exit("No output folder selected.");
    } else {
        outDir = inputDir;
        print("Output folder: " + outDir + " (same as input)");
    }

    // Check for existing outputs (resume capability)
    existingCSVs = 0;
    for (i=0; i<tifFiles.length; i++) {
        if (i == 0) {
            csvPath = outDir + baseName + "_measurements.csv";
        } else {
            currentBase = stripExt(tifFiles[i]);
            underscorePos = lastIndexOf(tifFiles[i], "_");
            suffix = "";
            if (underscorePos >= 0) {
                suffix = substring(tifFiles[i], underscorePos, lengthOf(tifFiles[i]));
                suffix = replace(suffix, ".tif", "");
                suffix = replace(suffix, ".tiff", "");
            }
            csvPath = outDir + baseName + "_measurements" + suffix + ".csv";
        }
        if (fileExists(csvPath)) existingCSVs++;
    }

    if (existingCSVs > 0) {
        Dialog.create("Resume Analysis?");
        Dialog.addMessage("Found " + existingCSVs + " existing CSV files in output folder.");
        Dialog.addChoice("Action", newArray("Skip existing (resume)", "Reprocess all"), "Skip existing (resume)");
        Dialog.show();
        skipExisting = (Dialog.getChoice() == "Skip existing (resume)");
    } else {
        skipExisting = false;
    }

    // ---------- 3) Load First Image and Draw Crop ROI ----------
    open(inputDir + firstFile);
    firstTitle = getTitle();

    // Loop until crop ROI is successfully drawn
    cropDrawn = false;
    while (!cropDrawn) {
        waitForUser("Draw Crop ROI",
            "Draw a RECTANGULAR ROI in the middle of the image.\n" +
            "This ROI will be applied to ALL images.\n\n" +
            "Draw ROI, then click OK.");

        getSelectionBounds(cropX, cropY, cropW, cropH);
        if (cropW == 0 || cropH == 0) {
            Dialog.create("No ROI Drawn");
            Dialog.addMessage("No ROI detected. Please draw a rectangular crop ROI.");
            Dialog.addChoice("Action", newArray("Try again", "Cancel analysis"), "Try again");
            Dialog.show();
            if (Dialog.getChoice() == "Cancel analysis") {
                close(firstTitle);
                exit("User cancelled: no crop ROI drawn.");
            }
        } else {
            cropDrawn = true;
        }
    }

    print("\nCrop ROI: x=" + cropX + ", y=" + cropY + ", w=" + cropW + ", h=" + cropH);

    // Save crop ROI
    cropROIPath = outDir + baseName + "_crop_ROI.roi";
    saveAs("Selection", cropROIPath);
    print("Saved crop ROI: " + cropROIPath);

    // Check if stack and get dimensions
    getDimensions(imgW, imgH, imgC, imgSlices, imgFrames);
    isStack = (imgSlices > 1 || imgFrames > 1);

    // Duplicate and crop (protect original) - keep all slices for measurement
    run("Duplicate...", "title=Original_Cropped duplicate");
    selectWindow(firstTitle);
    close();
    selectWindow("Original_Cropped");

    // Create single-slice image for segmentation work (avoids "Convert Stack to Binary" dialog)
    if (isStack) {
        // For stacks: duplicate only the current slice (use the "use" parameter)
        setSlice(1);
        run("Duplicate...", "title=Segmentation_Working use");
    } else {
        run("Duplicate...", "title=Segmentation_Working");
    }
    selectWindow("Segmentation_Working");

    // Verify it's a single slice
    getDimensions(wTest, hTest, cTest, sTest, fTest);
    print("Segmentation image: " + wTest + "x" + hTest + ", slices=" + sTest + ", frames=" + fTest);

    // ---------- 4) Segmentation Preprocessing ----------

    // Optional rolling-ball (for segmentation visibility only)
    Dialog.create("Optional Rolling-Ball (Segmentation)");
    Dialog.addMessage("Apply rolling-ball background subtraction\nBEFORE thresholding? (helps with uneven illumination)");
    Dialog.addCheckbox("Apply rolling-ball", false);
    Dialog.addNumber("Radius (pixels)", 50);
    Dialog.show();
    doRollingBall = Dialog.getCheckbox();
    rbRadius = Dialog.getNumber();

    if (doRollingBall) {
        run("Subtract Background...", "rolling=" + rbRadius);
    }

    // 8-bit conversion
    run("8-bit");

    // Threshold: Otsu with option to adjust
    setAutoThreshold("Otsu dark");
    setOption("BlackBackground", false);

    Dialog.create("Threshold Method");
    Dialog.addMessage("Otsu threshold has been applied (preview shown).\n");
    Dialog.addChoice("Action", newArray("Accept Otsu (make binary now)", "Adjust threshold manually"), "Accept Otsu (make binary now)");
    Dialog.show();
    threshChoice = Dialog.getChoice();

    if (startsWith(threshChoice, "Adjust")) {
        run("Threshold...");
        waitForUser("Adjust Threshold",
            "Adjust the threshold as needed.\n\n" +
            "You can change the method or manually adjust sliders.\n\n" +
            "Click OK when satisfied (threshold will be applied).");
        if (isOpen("Threshold")) {
            selectWindow("Threshold");
            run("Close");
        }
    }

    // Final check: ensure we have only a single slice before converting to mask
    getDimensions(wCheck, hCheck, cCheck, sCheck, fCheck);
    if (sCheck > 1 || fCheck > 1) {
        // Force to single slice if somehow still a stack
        run("Duplicate...", "title=SingleSlice");
        close("Segmentation_Working");
        selectWindow("SingleSlice");
        rename("Segmentation_Working");
    }

    // Convert to mask (no dialog for single slice)
    setOption("BlackBackground", false);
    run("Convert to Mask");

    // Automatic Watershed
    run("Watershed");

    // ---------- 5) Analyze Particles (with rerun loop) ----------
    satisfied = 0;
    apSize = "";
    apCirc = "";

    while (!satisfied) {
        roiManager("reset");
        closeAllMasks();

        showMessage("Analyze Particles",
            "Next dialog:\n" +
            "  - TICK 'Add to Manager'\n" +
            "  - Show = 'Masks' (recommended)\n" +
            "  - Set size/circularity filters.");

        run("Analyze Particles...");

        nROI = roiManager("count");
        if (nROI == 0) {
            if (recoverROIsFromMask()) {
                nROI = roiManager("count");
            }
        }

        if (nROI == 0) {
            showMessage("No ROIs","No ROIs detected. Ensure 'Add to Manager' is ticked.\nTry again.");
            continue;
        }

        // Show ROIs without labels (labels are too cluttered during segmentation)
        roiManager("Show All without labels");

        Dialog.create("Proceed?");
        Dialog.addMessage("Found " + nROI + " colony ROIs (shown as outlines).");
        Dialog.addChoice("Action", newArray("Rerun Analyze Particles", "Proceed"), "Proceed");
        Dialog.show();

        if (startsWith(Dialog.getChoice(), "Proceed")) {
            satisfied = 1;
        } else {
            run("Remove Overlay");
        }
    }

    // Get Analyze Particles settings from last run (for logging)
    apSize = "user-defined";
    apCirc = "user-defined";

    // ---------- 6) Manual ROI Curation ----------
    waitForUser("Manual ROI Curation",
        "Inspect colony ROIs in ROI Manager.\n" +
        "Add/delete/edit as needed.\n" +
        "Click OK to proceed to MEASUREMENT setup.");

    nCol = roiManager("count");
    if (nCol <= 0) {
        close("Original_Cropped");
        close("Segmentation_Working");
        closeAllMasks();
        exit("No colony ROIs in manager.");
    }

    // Rename colony ROIs
    roiManager("Deselect");
    for (i=0; i<nCol; i++) {
        roiManager("Select", i);
        roiManager("Rename", "COL_"+pad5(i+1));
    }

    // Calculate total colony area
    totalArea = 0;
    for (i=0; i<nCol; i++) {
        roiManager("Select", i);
        getStatistics(area);
        totalArea += area;
    }

    // ---------- 7) Draw Agar Background ROI (on original grayscale) ----------
    close("Segmentation_Working");
    closeAllMasks();
    selectWindow("Original_Cropped");
    roiManager("Show All with labels");

    // Loop until background ROI is successfully drawn
    bgDrawn = false;
    while (!bgDrawn) {
        waitForUser("Draw Background ROI",
            "Now draw a BACKGROUND agar ROI on this GRAYSCALE image.\n" +
            "It will be added as 000_BACKGROUND.\n\n" +
            "Detected " + nCol + " colonies (total area: " + d2s(totalArea,0) + " pixels)\n\n" +
            "Draw ROI, then click OK.");

        // Check if any selection exists
        if (selectionType() == -1) {
            Dialog.create("No ROI Drawn");
            Dialog.addMessage("No ROI detected. Please draw a background ROI.");
            Dialog.addChoice("Action", newArray("Try again", "Cancel analysis"), "Try again");
            Dialog.show();
            if (Dialog.getChoice() == "Cancel analysis") {
                close("Original_Cropped");
                exit("User cancelled: no background ROI drawn.");
            }
        } else {
            // ROI was drawn successfully
            bgDrawn = true;
        }
    }

    roiManager("Add");
    bgIndex = roiManager("count") - 1;
    roiManager("Deselect");
    roiManager("Select", bgIndex);
    roiManager("Rename", "000_BACKGROUND");
    roiManager("Sort");

    // Re-enumerate after sort
    total = roiManager("count");
    for (j=0; j<total; j++) {
        roiManager("Select", j);
        if (j==0) {
            nm = "000_BACKGROUND";
        } else {
            nm = "COL_" + pad5(j);
        }
        roiManager("Rename", nm);
    }

    // ROI Validation: check overlaps
    overlaps = checkROIOverlap(0, total);
    if (overlaps.length > 0) {
        msg = "WARNING: Background ROI overlaps with " + overlaps.length + " colony ROI(s):\n";
        for (k=0; k<overlaps.length; k++) {
            roiManager("Select", overlaps[k]);
            msg = msg + "  - " + Roi.getName + "\n";
        }
        msg = msg + "\nThis may contaminate measurements. Proceed anyway?";
        Dialog.create("ROI Overlap Warning");
        Dialog.addMessage(msg);
        Dialog.addChoice("Action", newArray("Proceed anyway", "Cancel"), "Proceed anyway");
        Dialog.show();
        if (Dialog.getChoice() == "Cancel") {
            close("Original_Cropped");
            exit("User cancelled due to ROI overlap.");
        }
    }

    // Show labeled overlay
    RoiManager.useNamesAsLabels(true);
    run("Remove Overlay");
    roiManager("Show All with labels");

    waitForUser("Confirm ROIs",
        "ROIs ready:\n" +
        "  - 000_BACKGROUND = agar\n" +
        "  - COL_00001, COL_00002, ... = colonies\n\n" +
        "Click OK to start batch measurement.");

    // Build ROI name array for column renaming
    rcount = roiManager("count");
    roiNames = newArray(rcount);
    for (k=0; k<rcount; k++) {
        if (k==0) {
            roiNames[k] = "000_BACKGROUND";
        } else {
            roiNames[k] = "COL_" + pad5(k);
        }
    }

    // ---------- 8) Save ROI Set and Overlay Preview ----------
    roiZip = outDir + baseName + "_ROIs.zip";
    roiManager("Save", roiZip);
    print("Saved ROIs: " + roiZip);

    // Save overlay preview image
    selectWindow("Original_Cropped");
    roiManager("Show All with labels");
    run("Flatten");
    overlayPath = outDir + baseName + "_ROIs_overlay.png";
    saveAs("PNG", overlayPath);
    close();
    print("Saved overlay preview: " + overlayPath);

    // ---------- 9) Parameter Logging ----------
    paramFile = outDir + baseName + "_analysis_parameters.txt";
    paramLog = File.open(paramFile);
    print(paramLog, "=== Colony Analysis Parameters ===");
    print(paramLog, "Date/Time: " + getTimestamp());
    print(paramLog, "Input folder: " + inputDir);
    print(paramLog, "Output folder: " + outDir);
    print(paramLog, "Number of files: " + tifFiles.length);
    print(paramLog, "First file: " + firstFile);
    print(paramLog, "");
    print(paramLog, "--- Crop ROI ---");
    print(paramLog, "X: " + cropX);
    print(paramLog, "Y: " + cropY);
    print(paramLog, "Width: " + cropW);
    print(paramLog, "Height: " + cropH);
    print(paramLog, "");
    print(paramLog, "--- Segmentation ---");
    print(paramLog, "Rolling-ball applied: " + doRollingBall);
    if (doRollingBall) print(paramLog, "Rolling-ball radius: " + rbRadius);
    print(paramLog, "Threshold method: Otsu (with manual adjustment option)");
    print(paramLog, "Watershed: Yes (automatic)");
    print(paramLog, "Analyze Particles size: " + apSize);
    print(paramLog, "Analyze Particles circularity: " + apCirc);
    print(paramLog, "");
    print(paramLog, "--- ROIs ---");
    print(paramLog, "Number of colony ROIs: " + (rcount-1));
    print(paramLog, "Total colony area: " + d2s(totalArea,2) + " pixels");
    print(paramLog, "Background ROI: 000_BACKGROUND");
    if (overlaps.length > 0) {
        print(paramLog, "WARNING: Background overlaps with " + overlaps.length + " colony ROI(s)");
    }
    print(paramLog, "");
    print(paramLog, "--- Measurement ---");
    print(paramLog, "Measurement: Mean intensity only");
    print(paramLog, "Decimal places: 6");
    File.close(paramLog);
    print("Saved parameters: " + paramFile);

    // Close the original cropped image
    close("Original_Cropped");

    // ---------- 10) Batch Measurement Loop ----------
    print("\n=== Starting Batch Measurement ===");

    // Initialize error log
    errorLog = "";
    errorCount = 0;

    // Initialize summary data
    summaryFiles = newArray(tifFiles.length);
    summaryColonies = newArray(tifFiles.length);
    summaryBackground = newArray(tifFiles.length);
    summaryTimestamps = newArray(tifFiles.length);
    summaryStatus = newArray(tifFiles.length);

    startTime = getTime();

    for (fileIdx=0; fileIdx<tifFiles.length; fileIdx++) {
        currentFile = tifFiles[fileIdx];
        currentBase = stripExt(currentFile);

        // Determine CSV output path
        if (fileIdx == 0) {
            csvOut = outDir + baseName + "_measurements.csv";
        } else {
            underscorePos = lastIndexOf(currentFile, "_");
            suffix = "";
            if (underscorePos >= 0) {
                suffix = substring(currentFile, underscorePos, lengthOf(currentFile));
                suffix = replace(suffix, ".tif", "");
                suffix = replace(suffix, ".tiff", "");
            }
            csvOut = outDir + baseName + "_measurements" + suffix + ".csv";
        }

        // Check if skip existing
        if (skipExisting && fileExists(csvOut)) {
            print("\n[" + (fileIdx+1) + "/" + tifFiles.length + "] SKIPPED (exists): " + currentFile);
            summaryFiles[fileIdx] = currentFile;
            summaryColonies[fileIdx] = "skipped";
            summaryBackground[fileIdx] = "skipped";
            summaryTimestamps[fileIdx] = getTimestamp();
            summaryStatus[fileIdx] = "Skipped (existing)";
            continue;
        }

        // Progress indicator with time estimate
        elapsedTime = (getTime() - startTime) / 1000;
        if (fileIdx > 0) {
            avgTimePerFile = elapsedTime / fileIdx;
            remainingFiles = tifFiles.length - fileIdx;
            estimatedTimeRemaining = avgTimePerFile * remainingFiles;
            print("\n[" + (fileIdx+1) + "/" + tifFiles.length + "] Processing: " + currentFile);
            print("  Elapsed: " + d2s(elapsedTime,1) + "s | Est. remaining: " + d2s(estimatedTimeRemaining,1) + "s");
        } else {
            print("\n[" + (fileIdx+1) + "/" + tifFiles.length + "] Processing: " + currentFile);
        }

        // Try to process file (error handling)
        success = true;
        errorMsg = "";

        // Open image
        open(inputDir + currentFile);
        if (nImages == 0) {
            errorMsg = "Failed to open file";
            success = false;
        } else {
            currentTitle = getTitle();

            // Protect original: duplicate immediately
            run("Duplicate...", "title=ProcessingCopy duplicate");
            selectWindow(currentTitle);
            close();
            selectWindow("ProcessingCopy");

            // Apply same crop ROI
            makeRectangle(cropX, cropY, cropW, cropH);
            run("Crop");

            // Multi Measure on cropped original (no background subtraction)
            selectAllROIs_Strict("Multi Measure on " + currentFile);
            run("Set Measurements...", "mean decimal=6");
            run("Clear Results");
            roiManager("Deselect");
            roiManager("Multi Measure");

            // Check if results exist
            if (!isOpen("Results") || nResults == 0) {
                errorMsg = "Multi Measure produced no results";
                success = false;
            } else {
                // Fix column names (including Mean1 bug)
                renameResultsColumnsToUnderscore(roiNames);

                // Get background mean for summary
                selectWindow("Results");
                bgMean = Table.get("Mean_000_BACKGROUND", 0);

                // Save CSV
                saveAs("Results", csvOut);
                print("  Saved: " + csvOut);

                // Summary data
                summaryFiles[fileIdx] = currentFile;
                summaryColonies[fileIdx] = "" + (rcount-1);
                summaryBackground[fileIdx] = d2s(bgMean, 2);
                summaryTimestamps[fileIdx] = getTimestamp();
                summaryStatus[fileIdx] = "Success";
            }

            // Close image to free memory
            close("ProcessingCopy");
        }

        // Handle errors
        if (!success) {
            errorCount++;
            errorLog = errorLog + "[" + (fileIdx+1) + "] " + currentFile + ": " + errorMsg + "\n";
            print("  ERROR: " + errorMsg);
            summaryFiles[fileIdx] = currentFile;
            summaryColonies[fileIdx] = "error";
            summaryBackground[fileIdx] = "error";
            summaryTimestamps[fileIdx] = getTimestamp();
            summaryStatus[fileIdx] = "Error: " + errorMsg;
        }
    }

    // ---------- 11) Save Error Log (if any errors) ----------
    if (errorCount > 0) {
        errorFile = outDir + baseName + "_errors.txt";
        errLog = File.open(errorFile);
        print(errLog, "=== Batch Processing Errors ===");
        print(errLog, "Total errors: " + errorCount + " / " + tifFiles.length);
        print(errLog, "");
        print(errLog, errorLog);
        File.close(errLog);
        print("\nErrors logged to: " + errorFile);
    }

    // ---------- 12) Generate Summary CSV ----------
    summaryFile = outDir + baseName + "_summary.csv";
    summaryOut = File.open(summaryFile);
    print(summaryOut, "Filename,Number_of_Colonies,Mean_Background_Intensity,Timestamp,Status");
    for (i=0; i<tifFiles.length; i++) {
        print(summaryOut, summaryFiles[i] + "," + summaryColonies[i] + "," + summaryBackground[i] + "," + summaryTimestamps[i] + "," + summaryStatus[i]);
    }
    File.close(summaryOut);
    print("\nSaved summary: " + summaryFile);

    // ---------- 13) Done ----------
    totalElapsed = (getTime() - startTime) / 1000;
    print("\n=== Batch Analysis Complete ===");
    print("Completed: " + getTimestamp());
    print("Total time: " + d2s(totalElapsed,1) + " seconds");
    print("Files processed: " + tifFiles.length);
    print("Successful: " + (tifFiles.length - errorCount));
    print("Errors: " + errorCount);
    print("\nOutput files:");
    print("  - ROI set: " + roiZip);
    print("  - Crop ROI: " + cropROIPath);
    print("  - Overlay preview: " + overlayPath);
    print("  - Parameters: " + paramFile);
    print("  - Summary: " + summaryFile);
    print("  - CSV measurements: " + tifFiles.length + " files");
    if (errorCount > 0) print("  - Error log: " + errorFile);

    showMessage("Batch Analysis Complete",
        "Processed " + tifFiles.length + " TIF files in " + d2s(totalElapsed,1) + " seconds.\n" +
        "Successful: " + (tifFiles.length - errorCount) + "\n" +
        "Errors: " + errorCount + "\n\n" +
        "Outputs saved to:\n" + outDir + "\n\n" +
        "Check Log window for full details.");
}
