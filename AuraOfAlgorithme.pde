// ============================================================
//  THE ALGORITHM OF AN AURA — Main Sketch
//  Platform: Processing (Java)
//  Inputs:   Photo upload | Live camera capture | Mic | Mood quiz
// ============================================================

import processing.sound.*;
import processing.video.*;

// ── Global objects ───────────────────────────────────────────
AuraSystem   aura;
ColorPalette palette;
AudioIn      mic;
Amplitude    rmsAnalyzer;
FFT          fftAnalyzer;

// ── App state machine ─────────────────────────────────────────
//  0 = photo choice screen
//  1 = camera live preview
//  2 = voice screen
//  3 = mood screen
//  4 = aura screen
int     appState      = 0;
boolean photoLoaded   = false;
boolean voiceRecorded = false;

// ── Photo ─────────────────────────────────────────────────────
PImage  userPhoto;
color[] dominantColors = new color[5];
float[] primaryWeights = new float[5];
color[] nuanceColors   = new color[0];
float[] nuanceWeights  = new float[0];

// ── Camera ────────────────────────────────────────────────────
Capture  cam;
boolean  camStarted    = false;
boolean  camAvailable  = false;
PImage   capturedFrame = null;

// ── Voice data ────────────────────────────────────────────────
float   avgVolume    = 0.5;
float   avgPitch     = 0.5;
float   avgCentroid  = 0.5;
int     recordFrames = 0;
float   volumeAcc    = 0;
float   pitchAcc     = 0;
float   centroidAcc  = 0;
boolean isRecording  = false;
int     recordTimer  = 0;

// ── Mood answers ──────────────────────────────────────────────
float moodEnergy  = 0.5;
float moodValence = 0.5;
float moodFocus   = 0.5;
int   activeSlider = -1;

// ── Export ────────────────────────────────────────────────────
String  exportMessage  = "";
int     exportMsgTimer = 0;

// ── UI ────────────────────────────────────────────────────────
PFont titleFont, bodyFont;
final int FFT_BANDS = 512;

// =============================================================
void setup() {
  size(800, 600);
  smooth();
  titleFont = createFont("SansSerif.bold", 26, true);
  bodyFont  = createFont("SansSerif", 15, true);

  // ── Audio ──
  try {
    mic         = new AudioIn(this, 0);
    rmsAnalyzer = new Amplitude(this);
    fftAnalyzer = new FFT(this, FFT_BANDS);
    mic.start();
    rmsAnalyzer.input(mic);
    fftAnalyzer.input(mic);
    println("Audio initialized OK");
  } catch (Exception e) {
    println("Audio unavailable: " + e.getMessage());
  }

  // ── Check for cameras ──
  try {
    String[] cameras = Capture.list();
    if (cameras != null && cameras.length > 0) {
      camAvailable = true;
      println("Cameras found: " + cameras.length);
      for (String c : cameras) println("  " + c);
    } else {
      println("No cameras detected.");
    }
  } catch (Exception e) {
    println("Camera check failed: " + e.getMessage());
  }

  // ── Defaults ──
  dominantColors = new color[]{
    color(120, 80, 200), color(80, 180, 220),
    color(200, 100, 160), color(255, 220, 100), color(100, 220, 180)
  };
  palette = new ColorPalette(dominantColors, 0.5, 0.5);
  aura    = new AuraSystem(palette, primaryWeights, nuanceColors, nuanceWeights,
                            0.5, 0.5, 0.5, 0.5, 0.5);
}

// =============================================================
void draw() {
  background(18, 18, 32);
  fill(255); textAlign(LEFT, TOP); textSize(11);
  text("state:" + appState + "  frame:" + frameCount, 6, 4);

  switch (appState) {
    case 0: drawPhotoScreen();  break;
    case 1: drawCameraScreen(); break;
    case 2: drawVoiceScreen();  break;
    case 3: drawMoodScreen();   break;
    case 4: drawAuraScreen();   break;
  }

  // ── Audio accumulation ──
  if (isRecording && rmsAnalyzer != null && fftAnalyzer != null) {
    volumeAcc += rmsAnalyzer.analyze();
    float[] spectrum = new float[FFT_BANDS];
    fftAnalyzer.analyze(spectrum);

    int voiceLo = 1, voiceHi = 100;
    float maxAmp = 0; int maxBand = voiceLo;
    for (int i = voiceLo; i < voiceHi; i++) {
      if (spectrum[i] > maxAmp) { maxAmp = spectrum[i]; maxBand = i; }
    }
    pitchAcc += map(maxBand, voiceLo, voiceHi, 0, 1);

    float weightedSum = 0, ampSum = 0;
    for (int i = voiceLo; i < voiceHi; i++) {
      weightedSum += (i - voiceLo) * spectrum[i];
      ampSum      += spectrum[i];
    }
    float centroid = (ampSum > 0.001) ? (weightedSum / ampSum) / (voiceHi - voiceLo) : 0.5;
    centroidAcc += centroid;

    recordFrames++;
    recordTimer++;
  } else if (isRecording) {
    recordTimer++;
    recordFrames++;
  }

  // ── Feed live camera frames ──
  if (appState == 1 && camStarted && cam != null) {
    if (cam.available()) cam.read();
  }

  // ── Export message fade ──
  if (exportMsgTimer > 0) {
    exportMsgTimer--;
    fill(80, 220, 120, map(exportMsgTimer, 0, 120, 0, 255));
    textAlign(CENTER, CENTER); textFont(bodyFont); textSize(15);
    text(exportMessage, width/2, height - 30);
  }
}

// =============================================================
//  SCREENS
// =============================================================

// ── State 0: Photo choice ─────────────────────────────────────
void drawPhotoScreen() {
  drawHeader("Step 1 of 3 — Add Your Photo");
  fill(230, 230, 240); textFont(bodyFont); textAlign(CENTER, CENTER);

  if (!photoLoaded) {
    text("How would you like to provide your photo?", width/2, 110);

    drawOptionCard(width/2 - 160, height/2 - 30, 260, 160,
                   "Upload a Photo",
                   "Choose an existing image\nfrom your computer",
                   false);

    drawOptionCard(width/2 + 160, height/2 - 30, 260, 160,
                   "Take a Live Photo",
                   camAvailable ? "Use your webcam\nto snap a photo now"
                                : "No camera detected",
                   !camAvailable);
  } else {
    float tw = 220, th = 165;
    float tx = width/2 - tw/2, ty = height/2 - th/2 - 40;
    image(userPhoto, tx, ty, tw, th);
    text("Colours sampled from your photo:", width/2, ty + th + 28);
    for (int i = 0; i < dominantColors.length; i++) {
      fill(dominantColors[i]); noStroke();
      ellipse(width/2 - 80 + i*40, ty + th + 56, 26, 26);
    }
    drawButton("Change Photo", width/2 - 100, height - 70, false);
    drawButton("Next ->",      width/2 + 100, height - 70, false);
  }
}

// ── State 1: Live camera preview ─────────────────────────────
void drawCameraScreen() {
  drawHeader("Step 1 of 3 — Take a Live Photo");
  fill(230, 230, 240); textFont(bodyFont); textAlign(CENTER, CENTER);

  int previewW = 480, previewH = 360;
  int previewX = width/2 - previewW/2;
  int previewY = 85;

  if (!camStarted) {
    fill(30, 30, 50); noStroke();
    rect(previewX, previewY, previewW, previewH, 6);
    fill(160, 150, 190);
    text("Starting camera...", width/2, previewY + previewH/2);
    startCamera();
    return;
  }

  if (capturedFrame != null) {
    image(capturedFrame, previewX, previewY, previewW, previewH);

    noFill(); stroke(80, 220, 120); strokeWeight(3);
    rect(previewX, previewY, previewW, previewH, 6);
    noStroke();

    text("Photo captured! Colours sampled:", width/2, previewY + previewH + 22);
    for (int i = 0; i < dominantColors.length; i++) {
      fill(dominantColors[i]); noStroke();
      ellipse(width/2 - 80 + i*40, previewY + previewH + 48, 26, 26);
    }

    drawButton("<- Back",             width/2 - 280, height - 55, false);
    drawButton("Retake",              width/2 - 120, height - 55, false);
    drawButton("Use Photo & Next ->", width/2 + 100, height - 55, true);

  } else {
    if (cam != null && cam.width > 0) {
      pushMatrix();
      translate(previewX + previewW, previewY);
      scale(-1, 1);
      image(cam, 0, 0, previewW, previewH);
      popMatrix();

      float pulse = 0.5 + 0.5 * sin(frameCount * 0.15);
      fill(220, 50 + (int)(pulse*80), 50, 200 + (int)(pulse*55));
      noStroke();
      ellipse(previewX + 22, previewY + 22, 16, 16);
      fill(230, 230, 240);
      textAlign(LEFT, CENTER);
      text("LIVE", previewX + 36, previewY + 22);
      textAlign(CENTER, CENTER);
    } else {
      fill(30, 30, 50); noStroke();
      rect(previewX, previewY, previewW, previewH, 6);
      fill(160, 150, 190);
      text("Waiting for camera...", width/2, previewY + previewH/2);
    }

    text("Position yourself and press SPACE or click the button to capture.", width/2, previewY + previewH + 22);
    drawButton("Capture Photo  [SPACE]", width/2,      height - 55, true);
    drawButton("<- Back",               previewX + 40, height - 55, false);
  }
}

void drawOptionCard(float cx, float cy, float w, float h,
                    String title, String subtitle, boolean disabled) {
  boolean hover = (mouseX > cx - w/2 && mouseX < cx + w/2 &&
                   mouseY > cy - h/2 && mouseY < cy + h/2);
  color bg   = disabled ? color(30, 30, 48)
             : hover    ? color(70, 55, 110)
                        : color(45, 40, 72);
  color bord = disabled ? color(60, 60, 80)
             : hover    ? color(200, 160, 255)
                        : color(120, 100, 180);
  color fg   = disabled ? color(100, 100, 120) : color(230, 230, 245);

  fill(bg); stroke(bord); strokeWeight(2);
  rectMode(CENTER);
  rect(cx, cy, w, h, 12);
  rectMode(CORNER); noStroke();

  fill(fg); textFont(bodyFont); textSize(16); textAlign(CENTER, CENTER);
  text(title, cx, cy - 22);

  fill(disabled ? color(80, 80, 100) : color(170, 160, 200));
  textSize(13);
  text(subtitle, cx, cy + 16);

  if (!disabled) {
    fill(bord); textSize(22);
    text("→", cx, cy + 50);
  }
}

// ── State 2: Voice ────────────────────────────────────────────
void drawVoiceScreen() {
  drawHeader("Step 2 of 3 — Voice Recording");
  fill(230, 230, 240); textFont(bodyFont); textAlign(CENTER, CENTER);

  if (!voiceRecorded) {
    if (!isRecording) {
      text("Press R or click the button to start recording.", width/2, height/2 - 60);
      text("Speak naturally — describe how you feel right now.", width/2, height/2 - 20);
      drawButton("Start Recording  [R]", width/2, height/2 + 60, false);
    } else {
      float pulse = 0.5 + 0.5 * sin(frameCount * 0.15);
      fill(220, 50 + (int)(pulse*80), 50, 200 + (int)(pulse*55));
      noStroke();
      ellipse(width/2, height/2 - 20, 30, 30);
      fill(230, 230, 240);
      text("Recording... " + nf(recordTimer / 60.0, 1, 1) + "s", width/2, height/2 + 20);
      text("Press R or click Stop when you're done.", width/2, height/2 + 50);
      drawButton("Stop Recording  [R]", width/2, height/2 + 90, false);
    }
  } else {
    String volDesc   = avgVolume   < 0.35 ? "Soft"          : avgVolume   < 0.65 ? "Moderate"  : "Strong";
    String pitchDesc = avgPitch    < 0.35 ? "Deep"          : avgPitch    < 0.65 ? "Mid-range" : "High";
    String toneDesc  = avgCentroid < 0.35 ? "Warm & mellow" : avgCentroid < 0.65 ? "Balanced"  : "Bright & clear";

    text("Recording complete! (" + nf(recordTimer / 60.0, 1, 1) + "s)", width/2, height/2 - 60);
    text("Volume: " + volDesc + "  (" + nf(avgVolume,1,2) + ")", width/2, height/2 - 25);
    text("Pitch: "  + pitchDesc + "  (" + nf(avgPitch,1,2) + ")", width/2, height/2 + 5);
    text("Tone: "   + toneDesc  + "  (" + nf(avgCentroid,1,2) + ")", width/2, height/2 + 35);

    drawButton("Record Again", width/2 - 100, height - 70, false);
    drawButton("Next ->",      width/2 + 100, height - 70, false);
  }
}

// ── State 3: Mood ─────────────────────────────────────────────
void drawMoodScreen() {
  drawHeader("Step 3 of 3 — How Do You Feel?");
  fill(230, 230, 240); textFont(bodyFont); textAlign(CENTER, CENTER);
  text("Drag each slider to match your current state", width/2, 95);

  float barW = 300, barX = width/2 - barW/2;
  moodEnergy  = drawSlider("Calm",      "Energetic", moodEnergy,  barX, barW, height/2 - 90, 0);
  moodValence = drawSlider("Sad",       "Happy",     moodValence, barX, barW, height/2 - 20, 1);
  moodFocus   = drawSlider("Scattered", "Focused",   moodFocus,   barX, barW, height/2 + 50, 2);

  drawButton("Generate My Aura", width/2, height - 70, true);
}

float drawSlider(String leftLabel, String rightLabel, float value,
                  float barX, float barW, float y, int id) {
  fill(40, 40, 65); noStroke();
  rect(barX, y - 5, barW, 10, 5);

  fill(100, 80, 160);
  rect(barX, y - 5, barW * value, 10, 5);

  float handleX = barX + value * barW;
  fill(180, 140, 255); noStroke();
  ellipse(handleX, y, 22, 22);
  fill(255); textSize(10); textAlign(CENTER, CENTER);
  text(nf(value, 1, 1), handleX, y);

  fill(160, 150, 180); textFont(bodyFont); textSize(13);
  textAlign(RIGHT, CENTER);
  text(leftLabel, barX - 15, y);
  textAlign(LEFT, CENTER);
  text(rightLabel, barX + barW + 15, y);

  if (mousePressed && activeSlider == id) {
    value = constrain((mouseX - barX) / barW, 0, 1);
  }
  return value;
}

// ── State 4: Aura ─────────────────────────────────────────────
void drawAuraScreen() {
  try {
    aura.update();
    aura.display();
  } catch (Exception e) {
    println("Aura crash: " + e.getMessage());
    e.printStackTrace();
    fill(255, 0, 0); textAlign(CENTER, CENTER); textSize(14);
    text("Error: " + e.getMessage(), width/2, height/2);
  }

  fill(255, 255, 255, 80); textFont(bodyFont); textAlign(LEFT, TOP);
  text("Your Aura  |  ESC to restart", 20, 20);

  drawButton("Save Image  [S]", width/2, height - 45, false);
}

// =============================================================
//  UI helpers
// =============================================================
void drawHeader(String txt) {
  fill(180, 140, 255); textFont(titleFont); textAlign(CENTER, TOP);
  text(txt, width/2, 28);
  stroke(180, 140, 255); strokeWeight(1);
  line(60, 70, width-60, 70);
  noStroke();
}

void drawButton(String label, float x, float y, boolean highlight) {
  textFont(bodyFont);
  float bw = textWidth(label) + 50, bh = 44;
  color bg = highlight ? color(180, 140, 255) : color(50, 50, 80);
  color fg = highlight ? color(10, 10, 20)    : color(230, 230, 240);
  fill(bg); noStroke(); rectMode(CENTER);
  rect(x, y, bw, bh, 10);
  fill(fg); textAlign(CENTER, CENTER);
  text(label, x, y);
  rectMode(CORNER); noStroke();
}

boolean overButton(float x, float y) {
  return dist(mouseX, mouseY, x, y) < 90;
}

// =============================================================
//  Input handlers
// =============================================================
void keyPressed() {
  if (key == ' ' && appState == 0 && !photoLoaded) loadPhotoDialog();
  if (key == ' ' && appState == 1 && capturedFrame == null) captureFrame();
  if ((key=='r'||key=='R') && appState == 2 && !isRecording && !voiceRecorded) startRecording();
  if ((key=='r'||key=='R') && appState == 2 && isRecording) finishRecording();
  if (key == ESC && appState == 4) { appState = 0; resetAll(); key = 0; }
  if ((key=='s'||key=='S') && appState == 4) saveImage();
}

void mousePressed() {
  if (appState == 0) {
    if (!photoLoaded) {
      float cardW = 260, cardH = 160, cardCY = height/2 - 30;
      float uploadCX = width/2 - 160, camCX = width/2 + 160;
      if (mouseX > uploadCX - cardW/2 && mouseX < uploadCX + cardW/2 &&
          mouseY > cardCY - cardH/2   && mouseY < cardCY + cardH/2) {
        loadPhotoDialog();
      } else if (camAvailable &&
                 mouseX > camCX - cardW/2 && mouseX < camCX + cardW/2 &&
                 mouseY > cardCY - cardH/2 && mouseY < cardCY + cardH/2) {
        capturedFrame = null;
        appState = 1;
      }
    } else {
      if      (overButton(width/2 - 100, height - 70)) photoLoaded = false;
      else if (overButton(width/2 + 100, height - 70)) appState = 2;
    }
  }

  else if (appState == 1) {
    int previewX = width/2 - 240;
    if (capturedFrame != null) {
      if      (overButton(width/2 - 280, height - 55)) { capturedFrame = null; stopCamera(); appState = 0; }
      else if (overButton(width/2 - 120, height - 55)) capturedFrame = null;
      else if (overButton(width/2 + 100, height - 55)) { stopCamera(); photoLoaded = true; appState = 2; }
    } else {
      if      (overButton(width/2,       height - 55)) captureFrame();
      else if (overButton(previewX + 40, height - 55)) { stopCamera(); appState = 0; }
    }
  }

  else if (appState == 2) {
    if      (isRecording)                                             finishRecording();
    else if (!voiceRecorded)                                          startRecording();
    else if (overButton(width/2 - 100, height - 70))                 { voiceRecorded = false; startRecording(); }
    else if (overButton(width/2 + 100, height - 70))                 appState = 3;
  }

  else if (appState == 3) {
    float barW = 300, barX = width/2 - barW/2;
    float[] sliderYs = {height/2 - 90, height/2 - 20, height/2 + 50};
    activeSlider = -1;
    for (int i = 0; i < 3; i++) {
      if (mouseX >= barX - 15 && mouseX <= barX + barW + 15 &&
          mouseY >= sliderYs[i] - 18 && mouseY <= sliderYs[i] + 18) {
        activeSlider = i; break;
      }
    }
    if (activeSlider < 0 && overButton(width/2, height - 70)) generateAura();
  }

  else if (appState == 4) {
    if (overButton(width/2, height - 45)) saveImage();
  }
}

void mouseReleased() {
  activeSlider = -1;
}

// =============================================================
//  Export
// =============================================================
void saveImage() {
  String filename = "aura_" + year() + nf(month(),2) + nf(day(),2) +
                    "_" + nf(hour(),2) + nf(minute(),2) + nf(second(),2) + ".png";
  background(18, 18, 32);
  aura.update();
  aura.display();
  saveFrame(filename);
  exportMessage = "Image saved: " + filename;
  exportMsgTimer = 180;
  println("Saved: " + filename);
}

// =============================================================
//  Camera helpers
// =============================================================
void startCamera() {
  if (camStarted) return;
  try {
    String[] cameras = Capture.list();
    if (cameras == null || cameras.length == 0) { println("No cameras."); return; }
    String chosen = cameras[0];
    for (String c : cameras) {
      String cl = c.toLowerCase();
      if (cl.contains("facetime") || cl.contains("built-in") ||
          cl.contains("integrated") || cl.contains("webcam") || cl.contains("front")) {
        chosen = c; break;
      }
    }
    println("Opening camera: " + chosen);
    cam = new Capture(this, 640, 480, chosen, 30);
    cam.start();
    camStarted = true;
  } catch (Exception e) {
    println("Camera open failed: " + e.getMessage());
  }
}

void captureFrame() {
  if (cam == null || cam.width == 0) return;
  capturedFrame = cam.get();
  capturedFrame.loadPixels();
  dominantColors = extractDominantColors(capturedFrame, 5);
  println("Captured: " + capturedFrame.width + "x" + capturedFrame.height);
}

void stopCamera() {
  if (cam != null && camStarted) {
    try { cam.stop(); } catch (Exception e) { println("cam.stop error: " + e); }
    camStarted = false;
  }
}

// =============================================================
//  Photo loading (upload path)
// =============================================================
void loadPhotoDialog() {
  selectInput("Choose a photo (JPG or PNG):", "photoSelected");
}

void photoSelected(File f) {
  if (f == null) return;
  String name = f.getName().toLowerCase();
  if (!(name.endsWith(".jpg") || name.endsWith(".jpeg") || name.endsWith(".png") ||
        name.endsWith(".gif") || name.endsWith(".bmp") || name.endsWith(".tif") ||
        name.endsWith(".tiff"))) {
    println("Unsupported format: " + name); return;
  }
  userPhoto = loadImage(f.getAbsolutePath());
  if (userPhoto == null) return;
  userPhoto.resize(400, 300);
  userPhoto.loadPixels();
  dominantColors = extractDominantColors(userPhoto, 5);
  photoLoaded = true;
}

// =============================================================
//  HUE HISTOGRAM COLOUR EXTRACTION
// =============================================================
color[] extractDominantColors(PImage img, int n) {
  img.loadPixels();

  int NUM_BINS = 36;
  int[]   binCounts = new int[NUM_BINS];
  float[] binSumR   = new float[NUM_BINS];
  float[] binSumG   = new float[NUM_BINS];
  float[] binSumB   = new float[NUM_BINS];
  float[] binSumSat = new float[NUM_BINS];
  int greyCount = 0;
  float greyR = 0, greyG = 0, greyB = 0;
  float SAT_THRESHOLD = 12;

  for (int i = 0; i < img.pixels.length; i++) {
    float r = red(img.pixels[i]);
    float g = green(img.pixels[i]);
    float b = blue(img.pixels[i]);
    float[] hsb = rgbToHsb(r, g, b);
    if (hsb[2] < 8 || hsb[2] > 97) continue;
    if (hsb[1] < SAT_THRESHOLD) {
      greyCount++; greyR += r; greyG += g; greyB += b;
    } else {
      int bin = constrain((int)(hsb[0] / 10), 0, NUM_BINS - 1);
      binCounts[bin]++;
      binSumR[bin] += r; binSumG[bin] += g; binSumB[bin] += b;
      binSumSat[bin] += hsb[1];
    }
  }

  ArrayList<float[]> peaks = new ArrayList<float[]>();
  for (int bi = 0; bi < NUM_BINS; bi++) {
    if (binCounts[bi] == 0) continue;
    peaks.add(new float[]{
      binSumR[bi]/binCounts[bi], binSumG[bi]/binCounts[bi], binSumB[bi]/binCounts[bi],
      binCounts[bi], binSumSat[bi]/binCounts[bi], bi * 10 + 5
    });
  }

  println("Hue histogram: " + peaks.size() + " bins, " + greyCount + " grey px");

  if (peaks.size() < n && greyCount > 10)
    peaks.add(new float[]{greyR/greyCount, greyG/greyCount, greyB/greyCount, greyCount, 0, -1});

  if (peaks.size() <= n) {
    color[] out = new color[n];
    for (int j = 0; j < n; j++)
      out[j] = (j < peaks.size()) ? color(peaks.get(j)[0], peaks.get(j)[1], peaks.get(j)[2]) : color(128);
    return out;
  }

  boolean[] picked = new boolean[peaks.size()];
  int[] pickOrder = new int[n];
  int first = 0; float biggest = -1;
  for (int j = 0; j < peaks.size(); j++) {
    if (peaks.get(j)[3] > biggest) { biggest = peaks.get(j)[3]; first = j; }
  }
  picked[first] = true; pickOrder[0] = first;

  for (int p = 1; p < n; p++) {
    ArrayList<Integer> vi = new ArrayList<Integer>();
    ArrayList<Float>   sc = new ArrayList<Float>();
    for (int j = 0; j < peaks.size(); j++) {
      if (picked[j]) continue;
      float minHD = Float.MAX_VALUE;
      for (int k = 0; k < p; k++) {
        float dh = abs(peaks.get(j)[5] - peaks.get(pickOrder[k])[5]);
        if (dh > 180) dh = 360 - dh;
        if (peaks.get(j)[5] < 0 || peaks.get(pickOrder[k])[5] < 0) dh = 90;
        if (dh < minHD) minHD = dh;
      }
      float hueFactor = min(minHD, 150);
      if (minHD < 30) hueFactor *= 0.1;
      float satBonus  = 1.0 + peaks.get(j)[4] / 40.0;
      float sizeBonus = 1.0 + log(1 + peaks.get(j)[3]) * 0.18;
      vi.add(j); sc.add(hueFactor * satBonus * sizeBonus);
    }
    int ch = weightedRandomPick(vi, sc);
    if (ch < 0) { for (int j=0;j<peaks.size();j++) if(!picked[j]){ch=j;break;} }
    if (ch < 0) ch = 0;
    picked[ch] = true; pickOrder[p] = ch;
  }

  color[] out = new color[n];
  primaryWeights = new float[n];
  for (int j = 0; j < n; j++) {
    float[] pk = peaks.get(pickOrder[j]);
    out[j] = color(pk[0], pk[1], pk[2]);
    primaryWeights[j] = pk[3];
  }

  ArrayList<Integer> nCol = new ArrayList<Integer>();
  ArrayList<Float>   nWgt = new ArrayList<Float>();
  for (int j = 0; j < peaks.size(); j++) {
    if (picked[j]) continue;
    float[] pk = peaks.get(j);
    float bri = (pk[0] + pk[1] + pk[2]) / 3.0;
    if (bri < 40 || pk[3] < 10) continue;
    nCol.add(color(pk[0], pk[1], pk[2]));
    nWgt.add(pk[3]);
  }
  nuanceColors  = new color[nCol.size()];
  nuanceWeights = new float[nCol.size()];
  for (int j = 0; j < nCol.size(); j++) {
    nuanceColors[j] = nCol.get(j); nuanceWeights[j] = nWgt.get(j);
  }
  println("Nuance: " + nuanceColors.length + " secondary colours");
  return out;
}

int weightedRandomPick(ArrayList<Integer> idx, ArrayList<Float> scores) {
  if (idx.size() == 0) return -1;
  if (idx.size() == 1) return idx.get(0);
  float tw = 0;
  float[] w = new float[scores.size()];
  for (int i = 0; i < scores.size(); i++) { w[i] = scores.get(i)*scores.get(i); tw += w[i]; }
  if (tw <= 0) return idx.get(0);
  float t = random(tw); float c = 0;
  for (int i = 0; i < w.length; i++) { c += w[i]; if (c >= t) return idx.get(i); }
  return idx.get(idx.size()-1);
}

float[] rgbToHsb(float r, float g, float b) {
  float mx = max(r, max(g, b)), mn = min(r, min(g, b)), d = mx - mn;
  float h = 0;
  if (d > 0.001) {
    if      (mx == r) h = 60 * (((g-b)/d) % 6);
    else if (mx == g) h = 60 * (((b-r)/d) + 2);
    else              h = 60 * (((r-g)/d) + 4);
  }
  if (h < 0) h += 360;
  return new float[]{h, (mx>0.001)?(d/mx)*100:0, mx/255.0*100};
}

// =============================================================
//  Recording, Mood & Aura generation
// =============================================================
void startRecording() {
  isRecording = true; recordTimer = recordFrames = 0;
  volumeAcc = pitchAcc = centroidAcc = 0;
}

void finishRecording() {
  isRecording   = false;
  avgVolume     = (recordFrames > 0) ? constrain(volumeAcc / recordFrames * 8, 0, 1) : 0.5;
  avgPitch      = (recordFrames > 0) ? constrain(pitchAcc  / recordFrames,     0, 1) : 0.5;
  float rawCentroid = (recordFrames > 0) ? centroidAcc / recordFrames : 0.15;
  avgCentroid   = constrain(map(rawCentroid, 0.05, 0.35, 0, 1), 0, 1);
  voiceRecorded = true;
  println("Voice: vol=" + nf(avgVolume,1,2) + " pitch=" + nf(avgPitch,1,2) +
          " centroid=" + nf(avgCentroid,1,2));
}

void generateAura() {
  println("Generating aura...");
  palette  = new ColorPalette(dominantColors, moodValence, moodEnergy);
  aura     = new AuraSystem(palette, primaryWeights, nuanceColors, nuanceWeights,
                             avgPitch, avgVolume, avgCentroid, moodEnergy, moodFocus);
  appState = 4;
  println("Aura: " + aura.shapes.size() + " main + " + aura.nuances.size() + " nuance shapes.");
}

void resetAll() {
  photoLoaded = voiceRecorded = isRecording = false;
  capturedFrame  = null;
  activeSlider   = -1;
  recordTimer = recordFrames = 0;
  moodEnergy = moodValence = moodFocus   = 0.5;
  avgVolume  = avgPitch    = avgCentroid = 0.5;
  volumeAcc  = pitchAcc   = centroidAcc = 0;
  exportMessage  = "";
  exportMsgTimer = 0;
  stopCamera();
}
