// Host regression test. Generate synthetic audio, with no device or sound output.
#import "../../shims/mobile/OpusAudio.m"
#include <assert.h>
#include <math.h>

int main(void) {
    @autoreleasepool {
        EncoreOpusStream *stream = [EncoreOpusStream new];
        for (unsigned channels = 1; channels <= 2; channels++) {
            OpusEncoder *encoder = opus_encoder_create(48000, channels, OPUS_APPLICATION_AUDIO, NULL);
            assert(encoder);
            AudioStreamBasicDescription asbd = {
                .mFormatID = kAudioFormatOpus, .mSampleRate = 48000, .mChannelsPerFrame = channels
            };
            CMAudioFormatDescriptionRef format = NULL;
            assert(!CMAudioFormatDescriptionCreate(NULL, &asbd, 0, NULL, 0, NULL, NULL, &format));
            UInt8 data[10 * 4096];
            AudioStreamPacketDescription descriptions[10];
            size_t total = 0;
            for (int i = 0; i < 10; i++) {
                opus_int16 samples[1920];
                for (int j = 0; j < 960 * channels; j++)
                    samples[j] = 12000 * sin(2 * M_PI * 440 * (j / channels + 960 * i) / 48000);
                int n = opus_encode(encoder, samples, 960, data + total, 4096);
                assert(n > 0);
                descriptions[i] = (AudioStreamPacketDescription){total, 960, n};
                total += n;
            }
            CMBlockBufferRef block = NULL;
            assert(!CMBlockBufferCreateWithMemoryBlock(NULL, data, total, kCFAllocatorNull,
                                                       NULL, 0, total, 0, &block));
            for (int t = 0; t < 3; ++t) {
                CMTime pts = CMTimeMake(t == 2 ? 9 : t, 5);
                CMSampleBufferRef input = NULL;
                assert(!CMAudioSampleBufferCreateReadyWithPacketDescriptions(NULL, block, format,
                                                                            10, pts, descriptions, &input));
                CMSampleBufferRef output = [stream decode:input channels:channels];
                assert(output && CMSampleBufferGetNumSamples(output) == 9600);
                assert(CMTimeCompare(pts, CMSampleBufferGetPresentationTimeStamp(output)) == 0);
                assert(CMTimeCompare(CMTimeMake(1, 5), CMSampleBufferGetDuration(output)) == 0);
                assert(CMSampleBufferGetTotalSampleSize(output) == 9600 * channels * 2);
                assert(CMFormatDescriptionGetMediaSubType(CMSampleBufferGetFormatDescription(output)) == kAudioFormatLinearPCM);
                opus_int16 pcm[9600 * 2];
                assert(!CMBlockBufferCopyDataBytes(CMSampleBufferGetDataBuffer(output), 0, 9600 * channels * 2, pcm));
                int peak = 0;
                for (int i = 0; i < 9600 * channels; ++i) peak = MAX(peak, abs(pcm[i]));
                assert(peak > 1000);
                CFRelease(output);
                CFRelease(input);
            }
            CFRelease(block);
            CFRelease(format);
            opus_encoder_destroy(encoder);
        }
        puts("Opus mono, stereo, timestamps, seek and PCM output passed");
    }
}
