#import <Flutter/Flutter.h>

NS_ASSUME_NONNULL_BEGIN

@interface SuhamaUpscalerChannel : NSObject
+ (void)registerWithMessenger:(NSObject<FlutterBinaryMessenger>*)messenger
    NS_SWIFT_NAME(register(messenger:));
@end

NS_ASSUME_NONNULL_END
