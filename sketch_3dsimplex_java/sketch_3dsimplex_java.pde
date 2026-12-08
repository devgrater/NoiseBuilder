final int SCREEN_SIZE = 768;
//final int STEP_COUNT = 256; //default: 256 steps
final int LAYER_SIZE = 4096; //default: 256
final int ATLAS_DIMENSION = 4096;
final int GRID_SIZE = 8;
//16 means 16 points, per noise grid.

NoiseMakerComposite NoiseCompositeR = new NoiseMakerComposite()
  .add(new VoronoiMaker3D().setScale(4).setSeed(1212.1).initialize())
  .add(new VoronoiMaker3D().setScale(8).setSeed(1412.1).initialize());
  
  
NoiseMakerComposite NoiseCompositeG = new NoiseMakerComposite()
  .add(new VoronoiMaker3D().setScale(4).setSeed(1613.1).initialize())
  .add(new VoronoiMaker3D().setScale(8).setSeed(1513.1).initialize());
  
NoiseMakerComposite NoiseCompositeB = new NoiseMakerComposite()
  .add(new VoronoiMaker3D().setScale(4).setSeed(213.1).initialize())
  .add(new VoronoiMaker3D().setScale(8).setSeed(3513.1).initialize());

//Perlin composite
//NoiseMaker3D pm = new NoiseMakerComposite().
//add(new PerlinMaker3D().setScale(4).setSeed(4106).initialize()).
//add(new PerlinMaker3D().setScale(8).setSeed(4106).initialize()).
//add(new PerlinMaker3D().setScale(16).setSeed(4106).initialize())
;//new NoiseMakerMultiChannel().setR(NoiseCompositeR).setG(NoiseCompositeG).setB(NoiseCompositeB).setFileName("fx_voronoi_004.png");

//Blue noise: scale is the mask resolution in texels (use a power of two).
//The 4096 sheet repeats that tile, and "<name>_mask.png" is saved at native size.
final boolean USE_BLUE_NOISE = true;

//Simplex composite
NoiseMaker3D pm = USE_BLUE_NOISE
  ? new BlueNoiseMaker3D().setScale(256).setSeed(1).initialize().setFileName("blue_noise_01")
  : new NoiseMakerComposite().
    add(new SimplexMaker3D().setScale(4).setSeed(4106).initialize()).
    add(new SimplexMaker3D().setScale(8).setSeed(4106).initialize()).
    add(new SimplexMaker3D().setScale(16).setSeed(4106).initialize()).
    setFileName("simplex_01");


/*new NoiseMakerComposite()
  .add(new VoronoiMaker3D().setScale(4).setSeed(1212.1).initialize())
  .add(new VoronoiMaker3D().setScale(8).setSeed(1412.1).initialize())
  .add(new VoronoiMaker3D().setScale(16).setSeed(1552.1).initialize())
  .add(new VoronoiMaker3D().setScale(32).setSeed(1132.1).initialize());*/
  //.add(new VoronoiMaker3D().setScale(8).setSeed(4412.1).setFlipped(true).initialize())
  //.add(new PerlinMaker3D().setScale(4).setSeed(12132.1).initialize())
  //.add(new PerlinMaker3D().setScale(8).setSeed(1232.1).initialize());
  
//NoiseMaker3D pm = new VoronoiMaker3D().setScale(8).setSeed(1212.1).setNormalized(true).initialize();
/*
new NoiseMakerMultiChannel()
  .setR(new VoronoiMaker3D().setScale(12).setSeed(1212.1).setFlipped().initialize())
  .setG(new VoronoiMaker3D().setScale(12).setSeed(1412.1).setFlipped().initialize())
  .setB(new VoronoiMaker3D().setScale(12).setSeed(1612.1).setFlipped().initialize())
  .setFileName("CellNoise_01");*/

int step_val;
int drawHeadX = 0;
int drawHeadY = 0;
int drawIndex = 0;
PImage offscreen = createImage(4096, 4096, RGB);
boolean hasStopped = false;

void settings(){
  size(SCREEN_SIZE, SCREEN_SIZE);
}

void setup() {
  
  
}



void draw(){
  
  int rowCount = ATLAS_DIMENSION / LAYER_SIZE; //onceyou draw this many pics, switch to next row
  int STEP_COUNT = rowCount * rowCount;
  
  if(step_val >= STEP_COUNT){
    //stop drawing!
    if(!hasStopped){
      String saveName = pm.getFileName() + ".png";
      offscreen.save(saveName);
      if (pm instanceof BlueNoiseMaker3D) {
        ((BlueNoiseMaker3D) pm).saveMask(pm.getFileName() + "_mask");
      }
      print("File saved as " + saveName);
      hasStopped = true;
    }
  }
  else{
    //background(0);
    //float rads = TWO_PI / stepCount * i;
    //int seed = seedFromRad(rads);
    //noiseSeed(seed);
    noiseInRange(offscreen, drawHeadX, drawHeadY, drawHeadX + LAYER_SIZE, drawHeadY + LAYER_SIZE, (step_val / (float)STEP_COUNT));
    drawIndex += 1;
    drawHeadX += LAYER_SIZE;
    if(drawIndex >= rowCount){
      drawIndex = 0;
      drawHeadY += LAYER_SIZE;
      drawHeadX = 0;
    }
    offscreen.updatePixels();
    image(offscreen, 0, 0, SCREEN_SIZE, SCREEN_SIZE);
  }
  step_val += 1;
  
}

void noiseInRange(PImage image, int startX, int startY, int endX, int endY, float z){
  int imageWidth = image.width;
  for(int x = startX; x < endX; x++){
    for(int y = startY; y < endY; y++){
      float localX = (x - startX) / ((float)(endX - startX));
      float localY = (y - startY) / ((float)(endY - startY));
      color noiseVal = pm.coloredNoise(localX, localY, z);//noise(localX, localY, z);
      //int pColor = (int)floor(noiseVal * 256);
      image.pixels[y * imageWidth + x] = noiseVal;
    }
  }
}

int seedFromRad(float rad){
  float xComponent = cos(rad);
  float yComponent = sin(rad);
  int res = (int)floor(167 * xComponent + 33 * yComponent);
  return res;
}
