// Runs the published SystemNotificationManager.mm and AudioEngine.mm as a small Mac
// Catalyst program. The first four checks are controls; the last one aborts.
#import <AVFoundation/AVFoundation.h>
#import <audioapi/ios/AudioAPIModule.h>
#import <audioapi/ios/system/AudioEngine.h>
#import <audioapi/ios/system/AudioSessionManager.h>
#import <audioapi/ios/system/SystemNotificationManager.h>
#include <audioapi/core/inputs/ActiveRecorderHandle.h>

@implementation RCTEventEmitter
@end

@implementation AudioAPIModule
- (void)invokeHandlerWithEventName:(audioapi::AudioEvent)eventName
                           payload:(audioapi::AudioEventPayload)payload
{
}
@end

@interface SystemNotificationManager (Private)
- (void)handleEngineConfigurationChange:(NSNotification *)notification;
@end

@interface AudioEngine (Private)
- (void)createAudioEngineIfNeeded;
- (void)destroyAudioEngine;
@end

@interface CountingAudioEngine : AudioEngine
@property (nonatomic) int restarts;
@end

@implementation CountingAudioEngine
- (void)restartAudioEngine
{
  self.restarts++;
}
@end

static SystemNotificationManager *manager;

static void deliverConfigurationChange(__unsafe_unretained id engine)
{
  [manager handleEngineConfigurationChange:
               [NSNotification notificationWithName:AVAudioEngineConfigurationChangeNotification
                                             object:engine]];
}

// AVFAudio posts the notification from its own queue, which can overlap -dealloc on another
// thread. This engine makes that overlap happen every time.
@interface DeallocatingAudioEngine : AVAudioEngine
@end

@implementation DeallocatingAudioEngine
- (void)dealloc
{
  __unsafe_unretained id engine = self;
  dispatch_sync(dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{
    @autoreleasepool {
      deliverConfigurationChange(engine);
    }
  });
}
@end

static void drainMainQueue(void)
{
  for (int i = 0; i < 20; i++) {
    CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.005, false);
  }
}

int main(void)
{
  setvbuf(stdout, nullptr, _IONBF, 0);

  CountingAudioEngine *audioEngine = [CountingAudioEngine new];
  AudioAPIModule *module = [AudioAPIModule new];
  module.audioEngine = audioEngine;
  module.audioSessionManager = [AudioSessionManager new];
  manager = [[SystemNotificationManager alloc] initWithAudioAPIModule:module];

  [audioEngine createAudioEngineIfNeeded];
  deliverConfigurationChange(audioEngine.audioEngine);
  drainMainQueue();
  printf("change on the current engine:   restarts %d (expected 1)\n", audioEngine.restarts);

  deliverConfigurationChange([AVAudioEngine new]);
  deliverConfigurationChange(nil);
  drainMainQueue();
  printf("change on another engine, nil:  restarts %d (expected 1)\n", audioEngine.restarts);

  @autoreleasepool {
    AVAudioEngine *replaced = audioEngine.audioEngine;
    [audioEngine destroyAudioEngine];
    [audioEngine createAudioEngineIfNeeded];
    deliverConfigurationChange(replaced);
    drainMainQueue();
  }
  printf("change on a replaced engine:    restarts %d (expected 1)\n", audioEngine.restarts);

  deliverConfigurationChange(audioEngine.audioEngine);
  drainMainQueue();
  printf("change on the new engine:       restarts %d (expected 2)\n", audioEngine.restarts);

  @autoreleasepool {
    DeallocatingAudioEngine *engine = [DeallocatingAudioEngine new];
    engine = nil;
  }
  drainMainQueue();
  printf("change on a deallocating engine: restarts %d (expected 2)\n", audioEngine.restarts);
  _exit(0);
}
