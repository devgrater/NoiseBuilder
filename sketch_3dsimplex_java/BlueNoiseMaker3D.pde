class BlueNoiseMaker3D extends NoiseMaker3D {

  // Tileable blue-noise dither mask, built with Ulichney's void-and-cluster
  // method: random points are repeatedly moved from the tightest cluster to
  // the largest void, then every texel is ranked in that insertion order.
  // The ranks are normalized to [0, 1], giving a uniform histogram together
  // with a blue (high-frequency) power spectrum.
  //
  // `scale` is the mask resolution in texels, not a feature count. A
  // scale x scale mask is generated once and sampled with nearest-neighbour
  // wrapping, so the saved 4096 sheet repeats it like a tiled dither texture.
  // Use a power of two: 64, 128 or 256 are the usual sizes. The field is
  // constant along z because blue noise is a 2D dither mask.

  private static final float FILTER_SIGMA = 1.5f;
  private static final int DEFAULT_RESOLUTION = 256;
  private static final int MIN_RESOLUTION = 16;
  private static final int MAX_RESOLUTION = 512;
  private static final float INITIAL_DENSITY = 0.1f;

  private int resolution;
  private float[] mask;       // normalized rank per texel, [0, 1]
  private int[] rankOf;
  private byte[] occupied;
  private float[] energy;     // circular Gaussian-filtered occupancy
  private float[] tieBreak;   // random ordering for equal-energy texels
  private int[] kernelDx;
  private int[] kernelDy;
  private float[] kernelWeight;
  private EnergyHeap oneHeap;   // max energy among occupied texels
  private EnergyHeap zeroHeap;  // min energy among empty texels
  private int oneCount;

  public BlueNoiseMaker3D() {
    this.name = "BlueNoise";
    this.scale = DEFAULT_RESOLUTION;
  }

  public BlueNoiseMaker3D(int scale, float seed) {
    super(scale, seed);
    this.name = "BlueNoise";
    initialize();
  }

  @Override
  public NoiseMaker3D initialize() {
    this.name = "BlueNoise";
    resolution = constrain(scale, MIN_RESOLUTION, MAX_RESOLUTION);
    if (scale > MAX_RESOLUTION) {
      System.out.println("BlueNoiseMaker3D: scale capped at "
        + MAX_RESOLUTION + " (larger masks take too long to generate)");
    }
    int cellCount = resolution * resolution;
    oneHeap = null;
    zeroHeap = null;

    mask = new float[cellCount];
    rankOf = new int[cellCount];
    occupied = new byte[cellCount];
    energy = new float[cellCount];
    tieBreak = new float[cellCount];
    java.util.Arrays.fill(rankOf, -1);

    buildKernel();

    randomSeed((long) this.seed * 100000L);
    for (int i = 0; i < cellCount; i++) {
      tieBreak[i] = random(1);
    }

    // Start from a sparse random pattern; the swap loop below turns it into
    // the homogeneous initial pattern described in Ulichney's paper.
    int initialOnes = max(1, round(cellCount * INITIAL_DENSITY));
    for (int placed = 0; placed < initialOnes; ) {
      int index = (int) random(cellCount);
      if (occupied[index] == 0) {
        occupied[index] = 1;
        placed++;
      }
    }
    for (int i = 0; i < cellCount; i++) {
      if (occupied[i] != 0) {
        addEnergy(i, 1.0f);
      }
    }
    oneCount = initialOnes;

    oneHeap = new EnergyHeap(cellCount, true);
    zeroHeap = new EnergyHeap(cellCount, false);
    for (int i = 0; i < cellCount; i++) {
      if (occupied[i] != 0) {
        oneHeap.insert(i);
      }
      else {
        zeroHeap.insert(i);
      }
    }

    // Move the tightest cluster of ones into the largest void until the
    // largest void is the cluster that was just removed.
    int guard = cellCount * 16;
    while (guard-- > 0 && !oneHeap.isEmpty() && !zeroHeap.isEmpty()) {
      int tightest = oneHeap.peek();
      removePoint(tightest);
      int largestVoid = zeroHeap.peek();
      if (largestVoid == tightest) {
        addPoint(tightest);
        break;
      }
      addPoint(largestVoid);
    }

    int initialPatternOnes = oneCount;

    // The second pass starts from the same initial pattern, so keep a copy
    // before phase I consumes it.
    byte[] initialOccupied = occupied.clone();
    float[] initialEnergy = energy.clone();

    // Phase I: rank the initial ones, densest first, from high to low.
    int rank = initialPatternOnes - 1;
    while (!oneHeap.isEmpty()) {
      int tightest = oneHeap.peek();
      rankOf[tightest] = rank--;
      removePoint(tightest);
    }

    // Restore the initial pattern for phases II and III.
    System.arraycopy(initialOccupied, 0, occupied, 0, cellCount);
    System.arraycopy(initialEnergy, 0, energy, 0, cellCount);
    oneCount = initialPatternOnes;
    rebuildHeaps();

    // Phases II and III: keep filling the largest void, from low to high.
    rank = initialPatternOnes;
    while (!zeroHeap.isEmpty()) {
      int largestVoid = zeroHeap.peek();
      rankOf[largestVoid] = rank++;
      addPoint(largestVoid);
    }

    // Normalize the ranks to [0, 1]; this is the blue-noise threshold mask.
    float denominator = cellCount > 1 ? cellCount - 1 : 1;
    for (int i = 0; i < cellCount; i++) {
      mask[i] = rankOf[i] / denominator;
    }

    // Everything below is only needed while generating.
    rankOf = null;
    occupied = null;
    energy = null;
    tieBreak = null;
    oneHeap = null;
    zeroHeap = null;
    kernelDx = null;
    kernelDy = null;
    kernelWeight = null;
    return this;
  }

  private void buildKernel() {
    int radius = max(1, ceil(FILTER_SIGMA * 3.0f));
    int count = (2 * radius + 1) * (2 * radius + 1);
    kernelDx = new int[count];
    kernelDy = new int[count];
    kernelWeight = new float[count];
    float twoSigmaSq = 2.0f * FILTER_SIGMA * FILTER_SIGMA;
    int i = 0;
    for (int dy = -radius; dy <= radius; dy++) {
      for (int dx = -radius; dx <= radius; dx++) {
        kernelDx[i] = dx;
        kernelDy[i] = dy;
        kernelWeight[i] = exp(-(dx * dx + dy * dy) / twoSigmaSq);
        i++;
      }
    }
  }

  private void rebuildHeaps() {
    int cellCount = resolution * resolution;
    oneHeap = new EnergyHeap(cellCount, true);
    zeroHeap = new EnergyHeap(cellCount, false);
    for (int i = 0; i < cellCount; i++) {
      if (occupied[i] != 0) {
        oneHeap.insert(i);
      }
      else {
        zeroHeap.insert(i);
      }
    }
  }

  // Circular convolution update: adding or removing one point changes the
  // Gaussian energy of every texel in the kernel's neighbourhood.
  private void addEnergy(int centerIndex, float sign) {
    int cx = centerIndex % resolution;
    int cy = centerIndex / resolution;
    for (int k = 0; k < kernelWeight.length; k++) {
      int x = cx + kernelDx[k];
      if (x < 0) {
        x += resolution;
      }
      else if (x >= resolution) {
        x -= resolution;
      }
      int y = cy + kernelDy[k];
      if (y < 0) {
        y += resolution;
      }
      else if (y >= resolution) {
        y -= resolution;
      }
      int index = y * resolution + x;
      energy[index] += sign * kernelWeight[k];
      if (oneHeap != null) {
        (occupied[index] != 0 ? oneHeap : zeroHeap).update(index);
      }
    }
  }

  private void addPoint(int index) {
    occupied[index] = 1;
    zeroHeap.remove(index);
    oneHeap.insert(index);
    addEnergy(index, 1.0f);
    oneCount++;
  }

  private void removePoint(int index) {
    occupied[index] = 0;
    oneHeap.remove(index);
    zeroHeap.insert(index);
    addEnergy(index, -1.0f);
    oneCount--;
  }

  // Saves the mask at its native resolution: one texel per void-and-cluster
  // cell. This is the compact form most engines want for dithering; the
  // 4096 sheet saved by the sketch is this mask tiled with nearest sampling.
  public void saveMask(String fileName) {
    if (mask == null) {
      initialize();
    }
    PImage image = createImage(resolution, resolution, RGB);
    image.loadPixels();
    for (int i = 0; i < mask.length; i++) {
      float value = flipped ? 1.0f - mask[i] : mask[i];
      image.pixels[i] = color(toIntColor(value));
    }
    image.updatePixels();
    image.save(fileName + ".png");
  }

  @Override
  public float noise(float x, float y, float z) {
    if (mask == null) {
      initialize();
    }
    int ix = (int) (frac(x) * resolution);
    int iy = (int) (frac(y) * resolution);
    if (ix >= resolution) {
      ix = resolution - 1;
    }
    if (iy >= resolution) {
      iy = resolution - 1;
    }
    float value = mask[iy * resolution + ix];
    return flipped ? 1.0f - value : value;
  }

  private float frac(float value) {
    return value - floor(value);
  }

  // Indexed binary heap whose ordering is read live from the shared energy
  // array, so changing a texel's energy only costs two sifts.
  private class EnergyHeap {
    private final boolean maxHeap;
    private int[] pixels;
    private int[] position;
    private int size;

    EnergyHeap(int capacity, boolean maxHeap) {
      this.maxHeap = maxHeap;
      pixels = new int[capacity];
      position = new int[capacity];
      java.util.Arrays.fill(position, -1);
      size = 0;
    }

    private boolean comesFirst(int a, int b) {
      float energyA = energy[a];
      float energyB = energy[b];
      if (energyA == energyB) {
        // Equal energies are common (every empty texel starts at zero), so
        // break ties with a random value to avoid scan-order bias.
        return tieBreak[a] < tieBreak[b];
      }
      return maxHeap ? energyA > energyB : energyA < energyB;
    }

    private void swap(int a, int b) {
      int pixelA = pixels[a];
      int pixelB = pixels[b];
      pixels[a] = pixelB;
      pixels[b] = pixelA;
      position[pixelB] = a;
      position[pixelA] = b;
    }

    private void siftUp(int i) {
      while (i > 0) {
        int parent = (i - 1) >> 1;
        if (!comesFirst(pixels[i], pixels[parent])) {
          break;
        }
        swap(i, parent);
        i = parent;
      }
    }

    private void siftDown(int i) {
      while (true) {
        int left = (i << 1) + 1;
        if (left >= size) {
          break;
        }
        int best = left;
        int right = left + 1;
        if (right < size && comesFirst(pixels[right], pixels[left])) {
          best = right;
        }
        if (!comesFirst(pixels[best], pixels[i])) {
          break;
        }
        swap(i, best);
        i = best;
      }
    }

    void insert(int pixel) {
      pixels[size] = pixel;
      position[pixel] = size;
      size++;
      siftUp(size - 1);
    }

    void remove(int pixel) {
      int i = position[pixel];
      if (i < 0) {
        return;
      }
      size--;
      if (i != size) {
        pixels[i] = pixels[size];
        position[pixels[i]] = i;
        siftUp(i);
        siftDown(i);
      }
      position[pixel] = -1;
    }

    void update(int pixel) {
      int i = position[pixel];
      if (i < 0) {
        return;
      }
      siftUp(i);
      siftDown(i);
    }

    int peek() {
      return pixels[0];
    }

    boolean isEmpty() {
      return size == 0;
    }
  }
}
