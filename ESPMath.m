//
//  ESPMath.m
//  Own implementation.
//

#import "ESPMath.h"

void AXMatrixMultiply(const float a[16], const float b[16], float out[16]) {
    // column-major: out = a * b
    for (int col = 0; col < 4; col++) {
        for (int row = 0; row < 4; row++) {
            float sum = 0;
            for (int k = 0; k < 4; k++) {
                sum += a[k * 4 + row] * b[col * 4 + k];
            }
            out[col * 4 + row] = sum;
        }
    }
}

static float AXClip(const float m[16], int col, const float v[4]) {
    return m[col * 4 + 0] * v[0] +
           m[col * 4 + 1] * v[1] +
           m[col * 4 + 2] * v[2] +
           m[col * 4 + 3] * v[3];
}

int AXWorldToScreen(const float mvp[16], const float world[3],
                    float screenWidth, float screenHeight, float out[2]) {
    float v[4] = {world[0], world[1], world[2], 1.0f};
    float cx = AXClip(mvp, 0, v);
    float cy = AXClip(mvp, 1, v);
    float cw = AXClip(mvp, 3, v);
    if (cw < 0.001f) {
        return 0;
    }
    float ndcX = cx / cw;
    float ndcY = cy / cw;
    out[0] = (ndcX * 0.5f + 0.5f) * screenWidth;
    out[1] = (1.0f - (ndcY * 0.5f + 0.5f)) * screenHeight;
    return 1;
}
