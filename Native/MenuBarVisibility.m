#import "MenuBarVisibility.h"

#import <dlfcn.h>

// macOS 27's assessment-mode service can hold a temporary menu-bar allow list.
// Resolve its private entry points at runtime so there is no load-time dependency.
static Class configurationClass;
static Class assertionClass;

@protocol FBMenuBarConfiguration <NSObject>
- (instancetype)initWithAllowedSystemItems:(NSArray<NSNumber *> *)systemItems
                   allowedBundleIdentifiers:(NSArray<NSString *> *)bundles;
@end

@protocol FBMenuBarAssertion <NSObject>
- (void)activateWithConfiguration:(id<FBMenuBarConfiguration>)configuration
                completionHandler:(void (^)(NSError * _Nullable))completion;
- (void)invalidate;
@end

BOOL FBMenuBarVisibilityAvailable(void) {
    static BOOL available;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        if (!dlopen("/System/Library/PrivateFrameworks/MenuBarClientCore.framework/MenuBarClientCore",
                    RTLD_NOW | RTLD_LOCAL)) {
            return;
        }
        configurationClass = NSClassFromString(@"MBAssessmentModeConfiguration");
        assertionClass = NSClassFromString(@"MBAssessmentModeAssertion");
        available = [configurationClass instancesRespondToSelector:@selector(initWithAllowedSystemItems:allowedBundleIdentifiers:)]
                 && [assertionClass instancesRespondToSelector:@selector(activateWithConfiguration:completionHandler:)]
                 && [assertionClass instancesRespondToSelector:@selector(invalidate)];
    });
    return available;
}

@interface FBMenuBarVisibilityHold ()
@property (nonatomic, strong, nullable) id<FBMenuBarAssertion> assertion;
- (instancetype)initWithAssertion:(id<FBMenuBarAssertion>)assertion;
@end

@implementation FBMenuBarVisibilityHold

- (instancetype)initWithAssertion:(id<FBMenuBarAssertion>)assertion {
    self = [super init];
    if (self) {
        _assertion = assertion;
    }
    return self;
}

- (void)invalidate {
    id<FBMenuBarAssertion> assertion = _assertion;
    _assertion = nil;
    @try {
        [assertion invalidate];
    } @catch (NSException *exception) {
        NSLog(@"FoldBar: menu-bar visibility release failed (%@)", exception.name);
    }
}

- (void)dealloc {
    [self invalidate];
}

@end

static NSError *visibilityError(void) {
    return [NSError errorWithDomain:@"FoldBar.MenuBarVisibility" code:1 userInfo:nil];
}

void FBMenuBarRestrictVisibility(NSArray<NSString *> *allowedBundles,
                                void (^completion)(FBMenuBarVisibilityHold *, NSError *)) {
    void (^finish)(FBMenuBarVisibilityHold *, NSError *) = ^(FBMenuBarVisibilityHold *hold, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (error) {
                [hold invalidate];
            }
            completion(error ? nil : hold, error);
        });
    };

    if (!FBMenuBarVisibilityAvailable()) {
        finish(nil, visibilityError());
        return;
    }

    // These IDs cover the native system items on macOS 27, including Clock and Control Center.
    NSMutableArray<NSNumber *> *systemItems = [NSMutableArray arrayWithCapacity:64];
    for (NSInteger identifier = 0; identifier < 64; identifier++) {
        [systemItems addObject:@(identifier)];
    }

    FBMenuBarVisibilityHold *hold = nil;
    @try {
        id<FBMenuBarConfiguration> configuration = [(id<FBMenuBarConfiguration>)[configurationClass alloc]
            initWithAllowedSystemItems:[systemItems copy] allowedBundleIdentifiers:allowedBundles];
        id<FBMenuBarAssertion> assertion = [[assertionClass alloc] init];
        if (!configuration || !assertion) {
            finish(nil, visibilityError());
            return;
        }

        hold = [[FBMenuBarVisibilityHold alloc] initWithAssertion:assertion];
        [assertion activateWithConfiguration:configuration completionHandler:^(NSError *error) {
            finish(hold, error);
        }];
    } @catch (NSException *exception) {
        NSLog(@"FoldBar: menu-bar visibility request failed (%@)", exception.name);
        finish(hold, visibilityError());
    }
}
