//
//  ESPMath.h
//  Own world-to-screen math (column-major matrices, Unity layout).
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// out = a * b (column-major 4x4).
void AXMatrixMultiply(const float a[16], const float b[16], float out[16]);

/// Project a world point with an MVP matrix. Returns 0 if behind the camera.
int AXWorldToScreen(const float mvp[16], const float world[3],
                    float screenWidth, float screenHeight, float out[2]);

NS_ASSUME_NONNULL_END
