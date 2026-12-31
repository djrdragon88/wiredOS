// WiredOS: Firefox ESR is the hardware-decoded video browser on
// Braswell (VA-API via i965; Chromium dropped i965 support).
pref("media.ffmpeg.vaapi.enabled", true);
pref("media.hardware-video-decoding.enabled", true);
// Prefer H.264 (hardware-decoded) over VP9/AV1 (software-only here),
// e.g. on YouTube - the h264ify approach without an extension.
pref("media.mediasource.vp9.enabled", false);
pref("media.av1.enabled", false);
