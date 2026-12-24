#import <LuxVoice/LuxVoice.h>

#include "lux_voice.h"

#include <algorithm>
#include <cmath>
#include <cstring>
#include <deque>
#include <memory>
#include <vector>

namespace {

// The voices want 16000 to 48000 samples a second. A headset can have fewer, a studio microphone more: then every sample
// goes in several times, or several go in as one, and it is the other way round on the way out.
class Speaker final {
public:
	Speaker(NSInteger voice, double rate)
	: _voice(lux::Voice(std::min(std::max(int(voice), 0), lux::kVoices - 1)))
	, _given(std::min(std::max(int(std::lround(rate)), 4000), 384000))
	, _times(_given < 16000 ? (15999 + _given) / _given : 1)
	, _every(_given > 48000 ? (47999 + _given) / 48000 : 1)
	, _rate(_given * _times / _every) {
	}

	[[nodiscard]] int rate() const {
		return _given;
	}

	void say(const int16_t *samples, size_t count, std::vector<int16_t> &to) {
		if (!_changer) {
			_changer = std::make_unique<lux::VoiceChanger>(_voice, _rate, _character);
		}
		_waiting += int64_t(count);
		_part.clear();
		for (size_t i = 0; i != count; ++i) {
			const auto value = int(samples[i]);
			if (_every > 1) {
				_sum += value;
				if (++_summed == _every) {
					_part.push_back(int16_t(_sum / _every));
					_sum = _summed = 0;
				}
			} else {
				for (auto j = 1; j <= _times; ++j) {
					_part.push_back(int16_t(_before + (value - _before) * j / _times));
				}
				_before = value;
			}
		}
		_changer->push(_part.data(), _part.size());
		take(to);
	}

	void finish(std::vector<int16_t> &to) {
		if (!_changer) {
			return;
		}
		if (_summed > 0) {
			const auto value = int16_t(_sum / _summed);
			_changer->push(&value, 1);
			_sum = _summed = 0;
		}
		_changer->finish();
		take(to);
		_character = _changer->character();
		_changer = nullptr;
		_waiting = 0;
	}

private:
	void take(std::vector<int16_t> &to) {
		const auto count = _changer->ready() / size_t(_times) * size_t(_times);
		_part.resize(count);
		_changer->pull(_part.data(), count);
		for (size_t i = 0; i != count; i += size_t(_times)) {
			auto sum = 0;
			for (auto j = 0; j != _times; ++j) {
				sum += _part[i + size_t(j)];
			}
			const auto value = sum / _times;
			for (auto j = 1; j <= _every && _waiting > 0; ++j, --_waiting) {
				to.push_back(int16_t(_after + (value - _after) * j / _every));
			}
			_after = value;
		}
	}

	const lux::Voice _voice;
	const int _given;
	const int _times;
	const int _every;
	const int _rate;
	std::unique_ptr<lux::VoiceChanger> _changer;
	std::vector<float> _character;
	std::vector<int16_t> _part;
	int64_t _waiting = 0; // samples that went in and have not come out yet
	int _sum = 0;
	int _summed = 0;
	int _before = 0;
	int _after = 0;

};

NSData *Bytes(const std::vector<int16_t> &samples) {
	return [NSData dataWithBytes:samples.data() length:samples.size() * sizeof(int16_t)];
}

// How the samples lie in a buffer of the camera.
struct Layout {
	size_t channels = 0;
	size_t bytes = 0; // of one sample of one channel
	bool real = false;
	bool apart = false; // channel after channel

	static Layout Of(const AudioStreamBasicDescription *about) {
		auto result = Layout();
		if (!about || about->mFormatID != kAudioFormatLinearPCM || !about->mChannelsPerFrame) {
			return result;
		}
		result.apart = (about->mFormatFlags & kAudioFormatFlagIsNonInterleaved) != 0;
		result.real = (about->mFormatFlags & kAudioFormatFlagIsFloat) != 0;
		result.channels = about->mChannelsPerFrame;
		result.bytes = about->mBytesPerFrame / (result.apart ? 1 : result.channels);
		return result;
	}

	[[nodiscard]] bool known() const {
		return channels > 0 && (real ? (bytes == 4) : (bytes == 2 || bytes == 4));
	}

	[[nodiscard]] size_t at(size_t sample, size_t channel, size_t count) const {
		return (apart ? (channel * count + sample) : (sample * channels + channel)) * bytes;
	}

	[[nodiscard]] float read(const uint8_t *from) const {
		if (real) {
			auto value = 0.f;
			memcpy(&value, from, sizeof(value));
			return value * 32767.f;
		} else if (bytes == 2) {
			auto value = int16_t();
			memcpy(&value, from, sizeof(value));
			return float(value);
		}
		auto value = int32_t();
		memcpy(&value, from, sizeof(value));
		return float(value) / 65536.f;
	}

	void write(uint8_t *to, int16_t sample) const {
		if (real) {
			const auto value = float(sample) / 32767.f;
			memcpy(to, &value, sizeof(value));
		} else if (bytes == 2) {
			memcpy(to, &sample, sizeof(sample));
		} else {
			const auto value = int32_t(sample) * 65536;
			memcpy(to, &value, sizeof(value));
		}
	}
};

// A buffer whose sound is still being spoken.
struct Awaited {
	CMFormatDescriptionRef format = nullptr;
	CMTime time = kCMTimeInvalid;
	size_t count = 0;
};

} // namespace

@implementation LuxVoiceChanger {
	std::unique_ptr<Speaker> _speaker;
	std::vector<int16_t> _said;
}

- (instancetype)initWithVoice:(NSInteger)voice rate:(double)rate {
	self = [super init];
	if (self != nil) {
		_speaker = std::make_unique<Speaker>(voice, rate);
	}
	return self;
}

- (NSData *)change:(const int16_t *)samples count:(NSInteger)count {
	_said.clear();
	if (count > 0) {
		_speaker->say(samples, size_t(count), _said);
	}
	return Bytes(_said);
}

- (NSData *)finishPart {
	_said.clear();
	_speaker->finish(_said);
	return Bytes(_said);
}

@end

@implementation LuxSoundChanger {
	NSInteger _voice;
	std::unique_ptr<Speaker> _speaker;
	std::deque<Awaited> _awaited;
	std::vector<uint8_t> _bytes;
	std::vector<int16_t> _heard;
	std::vector<int16_t> _said;
}

- (instancetype)initWithVoice:(NSInteger)voice {
	self = [super init];
	if (self != nil) {
		_voice = voice;
	}
	return self;
}

- (void)dealloc {
	[self forget];
}

- (void)forget {
	for (const auto &awaited : _awaited) {
		CFRelease(awaited.format);
	}
	_awaited.clear();
	_said.clear();
}

- (void)beginPart {
	if (_speaker) {
		_speaker->finish(_said);
	}
	[self forget];
}

- (void)change:(CMSampleBufferRef)buffer give:(void (NS_NOESCAPE ^)(CMSampleBufferRef buffer))give {
	const auto format = CMSampleBufferGetFormatDescription(buffer);
	const auto data = CMSampleBufferGetDataBuffer(buffer);
	const auto about = format ? CMAudioFormatDescriptionGetStreamBasicDescription(format) : nullptr;
	const auto layout = Layout::Of(about);
	const auto samples = CMSampleBufferGetNumSamples(buffer);
	if (!data || !layout.known() || samples <= 0) {
		return;
	}
	const auto count = size_t(samples);
	_bytes.resize(count * layout.channels * layout.bytes);
	if (CMBlockBufferGetDataLength(data) < _bytes.size()
		|| CMBlockBufferCopyDataBytes(data, 0, _bytes.size(), _bytes.data()) != kCMBlockBufferNoErr) {
		return;
	}
	_heard.resize(count);
	for (size_t i = 0; i != count; ++i) {
		auto sum = 0.f;
		for (size_t channel = 0; channel != layout.channels; ++channel) {
			sum += layout.read(_bytes.data() + layout.at(i, channel, count));
		}
		const auto value = sum / float(layout.channels);
		_heard[i] = int16_t(std::lround(std::min(std::max(value, -32767.f), 32767.f)));
	}

	const auto rate = int(std::lround(about->mSampleRate));
	if (_speaker && _speaker->rate() != rate) { // another microphone
		_speaker->finish(_said);
		_speaker = nullptr;
	}
	if (!_speaker) {
		_speaker = std::make_unique<Speaker>(_voice, double(rate));
	}
	_awaited.push_back({
		(CMFormatDescriptionRef)CFRetain(format),
		CMSampleBufferGetPresentationTimeStamp(buffer),
		count,
	});
	_speaker->say(_heard.data(), count, _said);

	auto used = size_t(0);
	while (!_awaited.empty() && _said.size() - used >= _awaited.front().count) {
		const auto awaited = _awaited.front();
		_awaited.pop_front();
		if (const auto changed = [self bufferFor:awaited from:_said.data() + used]) {
			give(changed);
			CFRelease(changed);
		}
		used += awaited.count;
		CFRelease(awaited.format);
	}
	_said.erase(_said.begin(), _said.begin() + ptrdiff_t(used));
}

- (CMSampleBufferRef)bufferFor:(const Awaited &)awaited from:(const int16_t *)said CF_RETURNS_RETAINED {
	const auto layout = Layout::Of(CMAudioFormatDescriptionGetStreamBasicDescription(awaited.format));
	const auto size = awaited.count * layout.channels * layout.bytes;
	_bytes.resize(size);
	for (size_t i = 0; i != awaited.count; ++i) {
		for (size_t channel = 0; channel != layout.channels; ++channel) {
			layout.write(_bytes.data() + layout.at(i, channel, awaited.count), said[i]);
		}
	}
	CMBlockBufferRef block = nullptr;
	if (CMBlockBufferCreateWithMemoryBlock(kCFAllocatorDefault, nullptr, size, kCFAllocatorDefault, nullptr, 0, size, kCMBlockBufferAssureMemoryNowFlag, &block) != kCMBlockBufferNoErr) {
		return nullptr;
	}
	CMSampleBufferRef result = nullptr;
	if (CMBlockBufferReplaceDataBytes(_bytes.data(), block, 0, size) == kCMBlockBufferNoErr) {
		CMAudioSampleBufferCreateReadyWithPacketDescriptions(kCFAllocatorDefault, block, awaited.format, CMItemCount(awaited.count), awaited.time, nullptr, &result);
	}
	CFRelease(block);
	return result;
}

@end
