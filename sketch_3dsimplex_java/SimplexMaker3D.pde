class SimplexMaker3D extends NoiseMaker3D {

  // 3D simplex noise on a skewed tetrahedral lattice.
  // A gradient hash that repeats every `hashPeriod` lattice cells makes the
  // noise tile: shifting a sample by `tilePeriod` = 3 * hashPeriod lattice
  // units lands on the same lattice cells with the same gradients, so the
  // [0, 1] range wraps seamlessly in x, y and z.
  private static final float F3 = 1.0f / 3.0f;
  private static final float G3 = 1.0f / 6.0f;
  private static final float OUTPUT_GAIN = 42.0f; // empirical: fills ~[0, 1]

  private int hashPeriod = 2;
  private int tilePeriod = 6;
  private PVector[] gradients;

  public SimplexMaker3D() {
    this.name = "Simplex";
  }

  public SimplexMaker3D(int scale, float seed) {
    super(scale, seed);
    this.name = "Simplex";
    initialize();
  }

  @Override
  public NoiseMaker3D initialize() {
    this.name = "Simplex";
    // The simplex lattice repeats every 3 cells, so keep at least 2 hash
    // cells per axis to make neighbouring cells use different gradients.
    hashPeriod = max(2, round(scale / 3.0f));
    tilePeriod = hashPeriod * 3;

    randomSeed((long)this.seed * 100000);
    gradients = new PVector[hashPeriod * hashPeriod * hashPeriod];
    for (int i = 0; i < gradients.length; i++) {
      float gx = randomGaussian();
      float gy = randomGaussian();
      float gz = randomGaussian();
      float length = sqrt(gx * gx + gy * gy + gz * gz);
      if (length < 0.000001f) {
        gx = 1.0f;
        gy = 0.0f;
        gz = 0.0f;
        length = 1.0f;
      }
      gradients[i] = new PVector(gx / length, gy / length, gz / length);
    }
    return this;
  }

  private PVector getGradient(int x, int y, int z) {
    x = ((x % hashPeriod) + hashPeriod) % hashPeriod;
    y = ((y % hashPeriod) + hashPeriod) % hashPeriod;
    z = ((z % hashPeriod) + hashPeriod) % hashPeriod;
    return gradients[(x * hashPeriod + y) * hashPeriod + z];
  }

  private float cornerContribution(float dx, float dy, float dz, int x, int y, int z) {
    float attenuation = 0.6f - dx * dx - dy * dy - dz * dz;
    if (attenuation <= 0.0f) {
      return 0.0f;
    }
    PVector gradient = getGradient(x, y, z);
    float gradientDot = dx * gradient.x + dy * gradient.y + dz * gradient.z;
    attenuation *= attenuation;
    return attenuation * attenuation * gradientDot;
  }

  @Override
  public float noise(float x, float y, float z) {
    if (gradients == null) {
      initialize();
    }

    float loopX = x * tilePeriod;
    float loopY = y * tilePeriod;
    float loopZ = z * tilePeriod;

    // Skew into the simplex lattice.
    float skew = (loopX + loopY + loopZ) * F3;
    int i = (int) floor(loopX + skew);
    int j = (int) floor(loopY + skew);
    int k = (int) floor(loopZ + skew);

    float unskew = (i + j + k) * G3;
    float x0 = loopX - (i - unskew);
    float y0 = loopY - (j - unskew);
    float z0 = loopZ - (k - unskew);

    // Pick the tetrahedron that contains the sample.
    int i1, j1, k1, i2, j2, k2;
    if (x0 >= y0) {
      if (y0 >= z0) {
        i1 = 1; j1 = 0; k1 = 0; i2 = 1; j2 = 1; k2 = 0;
      } else if (x0 >= z0) {
        i1 = 1; j1 = 0; k1 = 0; i2 = 1; j2 = 0; k2 = 1;
      } else {
        i1 = 0; j1 = 0; k1 = 1; i2 = 1; j2 = 0; k2 = 1;
      }
    } else {
      if (y0 < z0) {
        i1 = 0; j1 = 0; k1 = 1; i2 = 0; j2 = 1; k2 = 1;
      } else if (x0 < z0) {
        i1 = 0; j1 = 1; k1 = 0; i2 = 0; j2 = 1; k2 = 1;
      } else {
        i1 = 0; j1 = 1; k1 = 0; i2 = 1; j2 = 1; k2 = 0;
      }
    }

    // Offsets to the four corners of the tetrahedron.
    float x1 = x0 - i1 + G3;
    float y1 = y0 - j1 + G3;
    float z1 = z0 - k1 + G3;
    float x2 = x0 - i2 + 2.0f * G3;
    float y2 = y0 - j2 + 2.0f * G3;
    float z2 = z0 - k2 + 2.0f * G3;
    float x3 = x0 - 1.0f + 3.0f * G3;
    float y3 = y0 - 1.0f + 3.0f * G3;
    float z3 = z0 - 1.0f + 3.0f * G3;

    float value = 0.0f;
    value += cornerContribution(x0, y0, z0, i, j, k);
    value += cornerContribution(x1, y1, z1, i + i1, j + j1, k + k1);
    value += cornerContribution(x2, y2, z2, i + i2, j + j2, k + k2);
    value += cornerContribution(x3, y3, z3, i + 1, j + 1, k + 1);

    float result = constrain(value * OUTPUT_GAIN * 0.5f + 0.5f, 0.0f, 1.0f);
    if (flipped) {
      return 1.0f - result;
    }
    return result;
  }
}
