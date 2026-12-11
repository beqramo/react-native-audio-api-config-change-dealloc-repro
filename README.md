# react-native-audio-api: abort when an AVAudioEngine posts a configuration change while it is deallocated

`SystemNotificationManager handleEngineConfigurationChange:` forms a `__weak` reference to
`notification.object`. AVFAudio posts that notification from its own queue, so it can arrive while
the engine is in `-dealloc` on another thread. Forming a weak reference to a deallocating object is
fatal in the Objective-C runtime.

## Run

A Mac with Xcode and npm. Nothing is installed: the script downloads the published
`react-native-audio-api` 1.0.2 (and `react-native` 0.88.2 for the jsi headers), compiles the
library's own `AudioEngine.mm` and `SystemNotificationManager.mm` for Mac Catalyst and runs them.

```sh
./run.sh
```

To run a local checkout of the library instead:

```sh
./run.sh /path/to/react-native-audio-api/packages/react-native-audio-api
```

## Actual

```
change on the current engine:   restarts 1 (expected 1)
change on another engine, nil:  restarts 1 (expected 1)
change on a replaced engine:    restarts 1 (expected 1)
change on the new engine:       restarts 2 (expected 2)
objc[…]: Cannot form weak reference to instance (0x…) of class DeallocatingAudioEngine. It is
possible that this object was over-released, or is in the process of deallocation.
Abort trap: 6
```

## Expected

```
change on a deallocating engine: restarts 2 (expected 2)
```

and exit code 0.

## What is simulated

On a device the overlap is a race. Here an `AVAudioEngine` subclass delivers the notification from
another queue inside its own `-dealloc`, so it happens every time. `stub/` holds the few React
declarations the two files include.
