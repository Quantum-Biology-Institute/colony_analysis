// ===== Colony Segmentation & Measurement (Multi Measure; Agar ROI or Rolling-ball; underscore headers) =====

macro "Colony Segmentation & Measurement [F1]" {

    // ---------- helpers ----------
    function latestMaskTitle() {
        list = getList("image.titles"); t = "";
        for (i=0; i<list.length; i++)
            if (indexOf(toLowerCase(list[i]), "mask") >= 0) t = list[i];
        return t;
    }
    function closeAllMasks() {
        list = getList("image.titles");
        for (i=0; i<list.length; i++)
            if (indexOf(toLowerCase(list[i]), "mask") >= 0) { selectWindow(list[i]); run("Close"); }
    }
    function recoverROIsFromMask() {
        t = latestMaskTitle(); if (t == "") return false;
        selectWindow(t);
        run("Analyze Particles...", "size=0-1000000000000 circularity=0.00-1.00 add show=Nothing");
        return roiManager("count") > 0;
    }
    function pad5(n){ if(n<10)return"0000"+n; if(n<100)return"000"+n; if(n<1000)return"00"+n; if(n<10000)return"0"+n; return""+n; }
    function selectAllROIs_Strict(stage){
        n = roiManager("count");
        if(n<=0){ showMessage("No ROIs","ROI Manager is empty at: "+stage); exit("No ROIs at "+stage); }
        idx = newArray(n); for(i=0;i<n;i++) idx[i]=i; roiManager("Select", idx);
    }
    function stripExt(name) {
        L = lengthOf(name); dot = -1;
        for (k=L-1; k>=0; k--) { ch = substring(name,k,k+1); if (ch==".") { dot=k; break; } }
        if (dot>0) return substring(name,0,dot);
        return name;
    }
    function sanitizeBase(h) { // alnum+underscore only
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
    // Rename columns like "Mean1" → "Mean_000_BACKGROUND", "StdDev2" → "StdDev_COL_00001"
    function renameResultsColumnsToUnderscore(names) {
        if (!isOpen("Results")) return;
        selectWindow("Results");
        heads = Table.headings;              // tab-delimited headings
        cols = split(heads, "\t");
        for (i=0; i<cols.length; i++) {
            h = cols[i];
            if (h=="Slice" || h=="Label" || h=="Time" || h==" ") continue;
            len = lengthOf(h);
            j = len - 1;
            while (j>=0) {
                ch = substring(h, j, j+1);
                if (ch>="0" && ch<="9") j--; else break;
            }
            if (j < len-1) {
                numStr = substring(h, j+1, len);
                idx = 0 + numStr;    // 1-based ROI index from Multi Measure
                if (idx>=1 && idx<=names.length) {
                    base = substring(h, 0, j+1);
                    if (endsWith(base, " ")) base = substring(base, 0, lengthOf(base)-1);
                    base = sanitizeBase(base);
                    newName = base + "_" + names[idx-1];
                    if (newName != h) Table.renameColumn(h, newName);
                }
            }
        }
        Table.update;
    }

    // ---------- 0) Prep ----------
    run("ROI Manager..."); roiManager("reset");
    run("Clear Results");
    srcTitle = getTitle();                      // ORIGINAL stack (measurement target for Agar ROI mode)
    baseName = stripExt(srcTitle);
    getDimensions(w,h,c,s,f);

    // ---------- 1) Working copy of FIRST slice (segmentation; non-destructive) ----------
    run("Duplicate...", "title=Working_Copy"); selectWindow("Working_Copy");
    if (s>1) { run("Make Substack...", "slices=1"); rename("Working_Copy"); }

    // Optional pre-threshold rolling ball on Working_Copy (preview)
    Dialog.create("Background on Working Copy");
    Dialog.addMessage("Apply rolling-ball BEFORE 8-bit? (preview opens)");
    Dialog.addCheckbox("Open Subtract Background dialog now", true);
    Dialog.show();
    if (Dialog.getCheckbox()) run("Subtract Background...");

    // 8-bit → blur → optional despeckle
    run("8-bit");
    run("Gaussian Blur...");   // choose sigma
    Dialog.create("Optional Despeckle"); Dialog.addCheckbox("Apply Despeckle (median 3x3)", false); Dialog.show();
    if (Dialog.getCheckbox()) run("Despeckle");

    // Threshold (user hits Apply) with fallback
    run("Threshold...");
    waitForUser("Thresholding","Use Threshold window, click 'Apply', then OK here.");
    setOption("BlackBackground", false);
    getThreshold(lo,hi);
    if (lo==-1 || hi==-1) {
        Dialog.create("No Threshold Detected");
        autoMethods=newArray("Otsu dark","Triangle dark","Default");
        Dialog.addChoice("Auto method", autoMethods, autoMethods[0]); Dialog.show();
        setAutoThreshold(Dialog.getChoice());
    }
    run("Convert to Mask");

    // Optional cleanup
    Dialog.create("Cleanup"); Dialog.addCheckbox("Fill Holes", false); Dialog.addCheckbox("Watershed", true); Dialog.show();
    if (Dialog.getCheckbox()) run("Fill Holes");
    if (Dialog.getCheckbox()) run("Watershed");

    // ---------- 2) Analyze Particles (rerun loop until satisfied) ----------
    satisfied=0;
    while(!satisfied){
        roiManager("reset"); closeAllMasks();
        showMessage("Analyze Particles",
            "Next dialog:\n • TICK 'Add to Manager'\n • Show = 'Masks' (recommended)\n • Set size/circularity.");
        run("Analyze Particles...");

        nROI = roiManager("count");
        if (nROI==0) if (recoverROIsFromMask()) nROI = roiManager("count");
        if (nROI==0){ showMessage("No ROIs","Rerun Analyze Particles and ensure 'Add to Manager' is ticked."); continue; }

        roiManager("Show All with labels");
        Dialog.create("Proceed?");
        Dialog.addMessage("Proceed with these "+nROI+" ROIs, or rerun Analyze Particles?");
        Dialog.addChoice("Action", newArray("Rerun","Proceed"), "Proceed");
        Dialog.show();
        if (startsWith(Dialog.getChoice(),"Proceed")) satisfied=1; else run("Remove Overlay");
    }

    // ---------- 3) Manual ROI QC ----------
    waitForUser("Inspect / Edit ROIs",
        "Use ROI Manager to add/delete/edit as needed.\nClick OK to continue to MEASUREMENT.");

    // ---------- 4) Choose MEASUREMENT background method ----------
    Dialog.create("Measurement Background");
    Dialog.addMessage("Choose how to handle background for measurement (whole stack):");
    modes = newArray("Agar ROI on ORIGINAL stack", "Rolling-ball on DUPLICATE of original stack");
    Dialog.addChoice("Method", modes, modes[0]); Dialog.show();
    method = Dialog.getChoice();

    // Common: normalize colony ROI names (COL_00001, COL_00002, …)
    nCol = roiManager("count"); if (nCol<=0){ showMessage("No ROIs","ROI Manager empty."); exit("No ROIs"); }
    roiManager("Deselect");
    for (i=0; i<nCol; i++){ roiManager("Select", i); roiManager("Rename", "COL_"+pad5(i+1)); }

    // ---------- 5) AGAR ROI mode ----------
    if (startsWith(method, "Agar ROI")) {
        selectWindow(srcTitle); // measure on ORIGINAL

        // Ask for agar background ROI; add → single-select → rename → sort to top
        waitForUser("Draw Background ROI",
            "On '"+srcTitle+"', draw a BACKGROUND agar ROI, then click OK.\nIt will be added as 000_BACKGROUND at the top.");
        roiManager("Add");
        bgIndex = roiManager("count")-1;
        roiManager("Deselect");
        roiManager("Select", bgIndex);
        roiManager("Rename", "000_BACKGROUND");
        roiManager("Sort");                         // background on top

        // Re-enumerate to guarantee final order + names
        total = roiManager("count");
        for (j=0; j<total; j++) {
            roiManager("Select", j);
            if (j==0) nm="000_BACKGROUND"; else nm="COL_"+pad5(j);
            roiManager("Rename", nm);
        }

        // Overlay labels show names
        RoiManager.useNamesAsLabels(true);
        run("Remove Overlay");
        roiManager("Show All with labels");

        // Select ALL ROIs and open Multi Measure on ORIGINAL
        selectAllROIs_Strict("Multi Measure (Agar ROI)");
        run("Set Measurements...", "mean decimal=6");
        selectWindow(srcTitle);
        roiManager("Multi Measure..."); // tick Measure all slices + One row per slice (remembered)

        // Post-process column names -> underscores
        rcount = roiManager("count");
        names = newArray(rcount);
        for (k=0; k<rcount; k++) {
            if (k==0) names[k] = "000_BACKGROUND";
            else names[k] = "COL_"+pad5(k);
        }
        renameResultsColumnsToUnderscore(names);

    // ---------- 6) ROLLING-BALL mode ----------
    } else {
        // Duplicate original, preview Subtract Background…
        selectWindow(srcTitle); run("Duplicate...", "title=RB_Subtracted"); selectWindow("RB_Subtracted");
        run("Subtract Background..."); // preview; original remains untouched

        // Overlay labels (optional, on RB_Subtracted)
        RoiManager.useNamesAsLabels(true);
        run("Remove Overlay");
        roiManager("Show All with labels");

        // Select ALL ROIs and open Multi Measure on RB_Subtracted
        selectAllROIs_Strict("Multi Measure (Rolling-ball)");
        run("Set Measurements...", "mean decimal=6");
        selectWindow("RB_Subtracted");
        roiManager("Multi Measure..."); // tick Measure all slices + One row per slice (remembered)

        // Post-process column names -> underscores (no background in this mode)
        rcount = roiManager("count");
        names = newArray(rcount);
        for (k=0; k<rcount; k++) names[k] = "COL_"+pad5(k+1); // start at 1
        renameResultsColumnsToUnderscore(names);
    }

    // ---------- 7) Auto-save with original name ----------
    Dialog.create("Save outputs?");
    Dialog.addCheckbox("Save ROIs and Results as CSV (auto-named)", true);
    Dialog.show();
    if (Dialog.getCheckbox()){
        outDir = getDirectory("Choose output folder (Cancel = skip)");
        if (outDir != ""){
            roiZip = outDir + baseName + "_ROIs.zip";
            csvOut = outDir + baseName + "_measurements.csv";
            roiManager("Save", roiZip);
            saveAs("Results", csvOut);
            print("Saved ROIs: " + roiZip);
            print("Saved CSV:  " + csvOut);
        } else print("Saving skipped.");
    }

    showMessage("Done",
        "Multi Measure finished.\n" +
        "• Agar ROI mode: 000_BACKGROUND is #1 and labeled.\n" +
        "• Rolling-ball mode: measured the RB_Subtracted duplicate.\n" +
        "• Results columns renamed to underscore format.");
}
