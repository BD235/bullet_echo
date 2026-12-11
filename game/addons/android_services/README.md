# Android Platform Services Contract (Not Implemented / Untested in Desktop Build)

This folder documents the optional Android Kotlin/Java GDExtension/JNISingleton contract (`AshlineAds`) consumed by `scripts/platform/android_ad_provider.gd`.

## Expected Godot Singleton Name
`AshlineAds`

## Methods
- `initialize(consent_granted: boolean)`
- `is_rewarded_available(placement: String) -> boolean`
- `is_interstitial_available() -> boolean`
- `show_rewarded(placement: String, token: String)`
- `show_interstitial()`

## Signals
- `reward_earned(placement: String, token: String)` — emitted ONLY after verified ad-network completion callback.
- `rewarded_closed(completed: boolean)`
- `interstitial_closed()`

## Status
- Stubbed via `NullAdProvider` on desktop and when `AshlineAds` is absent.
- No ad SDK binary or Gradle dependency is bundled in this repository.
- Untested on physical Android hardware.
