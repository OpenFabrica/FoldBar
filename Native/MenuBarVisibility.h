#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface FBMenuBarVisibilityHold : NSObject
- (instancetype)init NS_UNAVAILABLE;
- (void)invalidate;
@end

BOOL FBMenuBarVisibilityAvailable(void);
void FBMenuBarRestrictVisibility(NSArray<NSString *> *allowedBundles,
                                void (^completion)(FBMenuBarVisibilityHold * _Nullable, NSError * _Nullable));

NS_ASSUME_NONNULL_END
