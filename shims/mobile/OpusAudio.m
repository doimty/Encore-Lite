#import <Foundation/Foundation.h>
#import <CoreMedia/CoreMedia.h>
#import <objc/runtime.h>
#include <opus/opus.h>

// Older AVSampleBufferAudioRenderer implementations may accept compressed
// Opus but fail during audio queue setup. Decode to interleaved signed PCM
// in the client so the system audio queue never needs an Opus decoder.
@interface EncoreOpusStream : NSObject {
    OpusDecoder *_decoder;
    CMAudioFormatDescriptionRef _pcm;
    unsigned _channels;
    CMTime _next;
}
- (CMSampleBufferRef)decode:(CMSampleBufferRef)sample channels:(unsigned)channels CF_RETURNS_RETAINED;
@end

@implementation EncoreOpusStream
- (void)dealloc {
    if (_decoder) opus_decoder_destroy(_decoder);
    if (_pcm) CFRelease(_pcm);
}

- (CMSampleBufferRef)decode:(CMSampleBufferRef)sample channels:(unsigned)channels {
    if (channels != 1 && channels != 2) return NULL;
    CMBlockBufferRef source = CMSampleBufferGetDataBuffer(sample);
    CMItemCount count = CMSampleBufferGetNumSamples(sample);
    if (!source || count <= 0 || count > 256 || !CMSampleBufferDataIsReady(sample)) return NULL;
    CMTime pts = CMSampleBufferGetPresentationTimeStamp(sample);
    if (!_decoder || !_pcm || channels != _channels) {
        if (_decoder) opus_decoder_destroy(_decoder);
        if (_pcm) CFRelease(_pcm);
        _pcm = NULL;
        _channels = channels;
        _decoder = opus_decoder_create(48000, channels, NULL);
        AudioStreamBasicDescription format = {
            .mSampleRate = 48000, .mFormatID = kAudioFormatLinearPCM,
            .mFormatFlags = kLinearPCMFormatFlagIsSignedInteger | kLinearPCMFormatFlagIsPacked,
            .mBytesPerPacket = 2 * channels, .mFramesPerPacket = 1,
            .mBytesPerFrame = 2 * channels, .mChannelsPerFrame = channels, .mBitsPerChannel = 16
        };
        if (!_decoder || CMAudioFormatDescriptionCreate(NULL, &format, 0, NULL, 0, NULL, NULL, &_pcm)) return NULL;
    } else if (CMTIME_IS_NUMERIC(_next) && CMTIME_IS_NUMERIC(pts) &&
               fabs(CMTimeGetSeconds(CMTimeSubtract(pts, _next))) > 0.001) {
        opus_decoder_ctl(_decoder, OPUS_RESET_STATE);
    }

    // 120 ms at 48 kHz is the maximum duration of one Opus packet.
    const unsigned maxFrames = 5760;
    size_t stride = channels * sizeof(opus_int16);
    opus_int16 *pcm = malloc(count * maxFrames * stride);
    if (!pcm) return NULL;
    unsigned char packet[8192];
    size_t length = CMBlockBufferGetDataLength(source), offset = 0, frames = 0;
    for (CMItemIndex i = 0; i < count; ++i) {
        size_t bytes = CMSampleBufferGetSampleSize(sample, i);
        if (!bytes || bytes > sizeof(packet) || bytes > length - offset ||
            CMBlockBufferCopyDataBytes(source, offset, bytes, packet)) {
            free(pcm);
            return NULL;
        }
        int n = opus_decode(_decoder, packet, (opus_int32)bytes, pcm + frames * channels, maxFrames, 0);
        if (n <= 0) { free(pcm); return NULL; }
        frames += n;
        offset += bytes;
    }
    _next = CMTimeAdd(pts, CMTimeMake(frames, 48000));
    CMBlockBufferRef block = NULL;
    size_t bytes = frames * stride;
    if (CMBlockBufferCreateWithMemoryBlock(NULL, pcm, bytes, kCFAllocatorMalloc, NULL, 0, bytes, 0, &block)) {
        free(pcm);
        return NULL;
    }
    CMSampleBufferRef result = NULL;
    CMAudioSampleBufferCreateReadyWithPacketDescriptions(NULL, block, _pcm, frames, pts, NULL, &result);
    CFRelease(block);
    return result;
}
@end

static void (*enqueueOriginal)(id, SEL, CMSampleBufferRef);
static const char streamKey;
static void enqueueAudio(id renderer, SEL cmd, CMSampleBufferRef sample) {
    CMFormatDescriptionRef format = sample ? CMSampleBufferGetFormatDescription(sample) : NULL;
    if (!format || CMFormatDescriptionGetMediaSubType(format) != kAudioFormatOpus) {
        enqueueOriginal(renderer, cmd, sample);
        return;
    }
    const AudioStreamBasicDescription *asbd = CMAudioFormatDescriptionGetStreamBasicDescription(format);
    if (!asbd) return;
    EncoreOpusStream *stream;
    @synchronized (renderer) {
        stream = objc_getAssociatedObject(renderer, &streamKey);
        if (!stream) {
            stream = [EncoreOpusStream new];
            objc_setAssociatedObject(renderer, &streamKey, stream, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    }
    CMSampleBufferRef pcm;
    @synchronized (stream) {
        pcm = [stream decode:sample channels:asbd->mChannelsPerFrame];
    }
    if (pcm) {
        enqueueOriginal(renderer, cmd, pcm);
        CFRelease(pcm);
    }
}

__attribute__((constructor))
static void installOpusAudio(void) {
    Class cls = objc_getClass("AVSampleBufferAudioRenderer");
    SEL selector = sel_registerName("enqueueSampleBuffer:");
    Method method = class_getInstanceMethod(cls, selector);
    if (!method) return;
    enqueueOriginal = (void *)method_getImplementation(method);
    class_replaceMethod(cls, selector, (IMP)enqueueAudio, method_getTypeEncoding(method));
}
