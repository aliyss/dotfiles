#target indesign
/*
 * Print the active document to the FHNW BA14 queue without InDesign's Print
 * dialog.  Under Wine the dialog never maps, but InDesign's print engine does
 * work (verified with a 5-page A4 landscape PostScript job that the queue
 * completed), so this sets the values the dialog would have set.
 *
 * Installed by home-manager as "Print BA14" in
 * Window > Utilities > Scripts.
 */
(function () {
  if (app.documents.length === 0) {
    alert("Print BA14: open a document first.");
    return;
  }

  var doc = app.activeDocument;
  var p = doc.printPreferences;

  try {
    p.printer = "BA14EP30001";
    p.ppd = "HP LaserJet 700 M712";

    // The HGK sheets are A4 landscape; print at 100 %, centered, all pages.
    p.paperSize = "A4";
    p.printPageOrientation = PrintPageOrientation.LANDSCAPE;
    p.scaleMode = ScaleModes.SCALE_WIDTH_HEIGHT;
    p.scaleWidth = 100;
    p.scaleHeight = 100;
    p.scaleProportional = true;
    p.pagePosition = PagePositions.CENTERED;
    p.pageRange = PageRange.ALL_PAGES;

    // Clear a print-to-file left over from an earlier print.
    p.printFile = new File("");

    doc.print(false);
  } catch (e) {
    alert("Print BA14 failed: " + e.name + ": " + e.message);
  }
})();
