#import "SuhamaUpscalerChannel.h"

#include <dispatch/dispatch.h>

#include <cstdint>
#include <cstring>
#include <string>
#include <vector>

#include "../../native/waifu2x_engine.h"

@implementation SuhamaUpscalerChannel

+ (void)registerWithMessenger:(NSObject<FlutterBinaryMessenger>*)messenger {
  FlutterMethodChannel* channel = [FlutterMethodChannel
      methodChannelWithName:@"com.vzpyr.suhama/upscaler"
            binaryMessenger:messenger];
  SuhamaUpscalerChannel* instance = [[SuhamaUpscalerChannel alloc] init];
  [channel setMethodCallHandler:^(FlutterMethodCall* call, FlutterResult result) {
    [instance handleMethodCall:call result:result];
  }];
}

- (void)handleMethodCall:(FlutterMethodCall*)call result:(FlutterResult)result {
  if ([call.method isEqualToString:@"releaseModel"]) {
    dispatch_async(
        dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
          suhama::ReleaseUpscaleModel();
          dispatch_async(dispatch_get_main_queue(), ^{
            result(@YES);
          });
        });
    return;
  }
  if (![call.method isEqualToString:@"upscaleImage"]) {
    result(FlutterMethodNotImplemented);
    return;
  }
  NSDictionary* arguments =
      [call.arguments isKindOfClass:[NSDictionary class]] ? call.arguments
                                                          : nil;
  FlutterStandardTypedData* typed = arguments[@"pixels"];
  NSString* paramPath = arguments[@"paramPath"];
  NSString* binPath = arguments[@"binPath"];
  NSNumber* widthNumber = arguments[@"width"];
  NSNumber* heightNumber = arguments[@"height"];
  NSNumber* prepaddingNumber = arguments[@"prepadding"];
  NSNumber* tileSizeNumber = arguments[@"tileSize"];
  if (arguments == nil ||
      ![typed isKindOfClass:[FlutterStandardTypedData class]] ||
      ![paramPath isKindOfClass:[NSString class]] ||
      ![binPath isKindOfClass:[NSString class]] ||
      ![widthNumber isKindOfClass:[NSNumber class]] ||
      ![heightNumber isKindOfClass:[NSNumber class]] || typed.data.length == 0 ||
      paramPath.length == 0 || binPath.length == 0) {
    result(@NO);
    return;
  }
  const int width = widthNumber.intValue;
  const int height = heightNumber.intValue;
  if (width <= 0 || height <= 0) {
    result(@NO);
    return;
  }
  const int prepadding =
      prepaddingNumber != nil ? prepaddingNumber.intValue : 18;
  const int tileSize = tileSizeNumber != nil ? tileSizeNumber.intValue : 256;
  std::vector<uint8_t> pixels(typed.data.length);
  std::memcpy(pixels.data(), typed.data.bytes, typed.data.length);
  std::string param(paramPath.UTF8String);
  std::string bin(binPath.UTF8String);
  dispatch_async(
      dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        std::vector<uint8_t> output;
        std::string error;
        const bool ok = suhama::UpscaleRgba(
            pixels,
            width,
            height,
            param,
            bin,
            prepadding,
            tileSize,
            &output,
            &error);
        dispatch_async(dispatch_get_main_queue(), ^{
          if (ok) {
            NSData* data = [NSData dataWithBytes:output.data()
                                          length:output.size()];
            result([FlutterStandardTypedData typedDataWithBytes:data]);
          } else if (!error.empty()) {
            result([FlutterError
                errorWithCode:@"UPSCALE_FAILED"
                      message:[NSString stringWithUTF8String:error.c_str()]
                      details:nil]);
          } else {
            result(@NO);
          }
        });
      });
}

@end
