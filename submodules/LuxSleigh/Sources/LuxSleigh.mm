#import <LuxSleigh/LuxSleigh.h>

#include "lux_santa.h"

#include <dispatch/dispatch.h>

#include <algorithm>
#include <cmath>
#include <iterator>
#include <memory>
#include <vector>

namespace {

constexpr auto kBallSide = 64;
constexpr auto kGlassRows = 48;
constexpr auto kPush = 26.f;

[[nodiscard]] CGFloat Part(uint32_t color, int shift) {
	return ((color >> shift) & 0xFF) / CGFloat(255.);
}

[[nodiscard]] CGColorSpaceRef Colors() {
	static const auto result = CGColorSpaceCreateDeviceRGB();
	return result;
}

// 32 bits for a pixel, blue first, multiplied: what the glass is computed in.
[[nodiscard]] CGContextRef CreateCanvas(int width, int height) {
	return CGBitmapContextCreate(
		nullptr,
		size_t(width),
		size_t(height),
		8,
		0,
		Colors(),
		CGBitmapInfo(kCGImageAlphaPremultipliedFirst) | CGBitmapInfo(kCGBitmapByteOrder32Little));
}

// A white ball without an edge, drawn once and then only made larger or smaller.
[[nodiscard]] CGImageRef CreateBall(bool cloud) {
	const auto context = CreateCanvas(kBallSide, kBallSide);
	if (!context) {
		return nullptr;
	}
	static const CGFloat snowColors[] = {
		1., 1., 1., 1.,
		246. / 255., 251. / 255., 1., 1.,
		190. / 255., 220. / 255., 250. / 255., 158. / 255.,
		150. / 255., 195. / 255., 240. / 255., 0.,
	};
	static const CGFloat snowPlaces[] = { 0., 0.3, 0.6, 1. };
	static const CGFloat cloudColors[] = {
		1., 1., 1., 242. / 255.,
		226. / 255., 240. / 255., 1., 140. / 255.,
		200. / 255., 225. / 255., 1., 0.,
	};
	static const CGFloat cloudPlaces[] = { 0., 0.45, 1. };
	const auto gradient = cloud
		? CGGradientCreateWithColorComponents(Colors(), cloudColors, cloudPlaces, 3)
		: CGGradientCreateWithColorComponents(Colors(), snowColors, snowPlaces, 4);
	const auto middle = CGPointMake(kBallSide / 2., kBallSide / 2.);
	CGContextDrawRadialGradient(context, gradient, middle, 0., middle, kBallSide / 2., 0);
	CGGradientRelease(gradient);
	const auto result = CGBitmapContextCreateImage(context);
	CGContextRelease(context);
	return result;
}

class Painter final : public Lux::SantaPainter {
public:
	Painter(CGContextRef context, CGImageRef snow, CGImageRef cloud)
	: _context(context)
	, _snow(snow)
	, _cloud(cloud)
	, _path(CGPathCreateMutable()) {
		CGContextSetLineCap(_context, kCGLineCapRound);
		CGContextSetLineJoin(_context, kCGLineJoinRound);
		CGContextSetInterpolationQuality(_context, kCGInterpolationLow);
	}
	Painter(const Painter &) = delete;
	Painter &operator=(const Painter &) = delete;
	~Painter() override {
		CGPathRelease(_path);
	}

	void save() override {
		CGContextSaveGState(_context);
	}
	void restore() override {
		CGContextRestoreGState(_context);
	}
	void move(float x, float y) override {
		CGContextTranslateCTM(_context, x, y);
	}
	void turn(float angle) override {
		CGContextRotateCTM(_context, angle);
	}
	void scale(float by) override {
		CGContextScaleCTM(_context, by, by);
	}

	void start() override {
		CGPathRelease(_path);
		_path = CGPathCreateMutable();
	}
	void moveTo(float x, float y) override {
		CGPathMoveToPoint(_path, nullptr, x, y);
	}
	void lineTo(float x, float y) override {
		CGPathAddLineToPoint(_path, nullptr, x, y);
	}
	void curveTo(float x1, float y1, float x2, float y2, float x, float y) override {
		CGPathAddCurveToPoint(_path, nullptr, x1, y1, x2, y2, x, y);
	}
	void close() override {
		CGPathCloseSubpath(_path);
	}
	void oval(float x, float y, float rx, float ry, float angle) override {
		const auto place = CGAffineTransformRotate(CGAffineTransformMakeTranslation(x, y), angle);
		CGPathAddEllipseInRect(_path, &place, CGRectMake(-rx, -ry, rx * 2., ry * 2.));
	}
	void box(float x, float y, float width, float height, float radius) override {
		// A corner that is larger than the half of a side is an error for the system.
		const auto corner = std::min({ radius, width / 2.f, height / 2.f });
		const auto rect = CGRectMake(x, y, width, height);
		if (corner > 0.f) {
			CGPathAddRoundedRect(_path, nullptr, rect, corner, corner);
		} else {
			CGPathAddRect(_path, nullptr, rect);
		}
	}

	void fill(uint32_t color) override {
		CGContextSetRGBFillColor(_context, Part(color, 16), Part(color, 8), Part(color, 0), Part(color, 24));
		CGContextBeginPath(_context);
		CGContextAddPath(_context, _path);
		CGContextFillPath(_context);
	}
	void fill(const Lux::SantaGradient &gradient) override {
		const auto count = gradient.colors.size();
		if (!count) {
			return;
		}
		auto parts = std::vector<CGFloat>();
		auto places = std::vector<CGFloat>();
		parts.reserve(count * 4);
		places.reserve(count);
		for (size_t i = 0; i != count; ++i) {
			const auto color = gradient.colors[i];
			for (const auto shift : { 16, 8, 0, 24 }) {
				parts.push_back(Part(color, shift));
			}
			places.push_back(i / CGFloat(std::max(count, size_t(2)) - 1));
		}
		const auto colors = CGGradientCreateWithColorComponents(Colors(), parts.data(), places.data(), count);
		if (!colors) {
			return;
		}
		const auto options = kCGGradientDrawsBeforeStartLocation | kCGGradientDrawsAfterEndLocation;
		const auto from = CGPointMake(gradient.x1, gradient.y1);
		CGContextSaveGState(_context);
		CGContextBeginPath(_context);
		CGContextAddPath(_context, _path);
		CGContextClip(_context);
		if (gradient.round) {
			CGContextDrawRadialGradient(_context, colors, from, 0., from, gradient.x2, options);
		} else {
			CGContextDrawLinearGradient(_context, colors, from, CGPointMake(gradient.x2, gradient.y2), options);
		}
		CGContextRestoreGState(_context);
		CGGradientRelease(colors);
	}
	void stroke(uint32_t color, float width) override {
		CGContextSetRGBStrokeColor(_context, Part(color, 16), Part(color, 8), Part(color, 0), Part(color, 24));
		CGContextSetLineWidth(_context, width);
		CGContextBeginPath(_context);
		CGContextAddPath(_context, _path);
		CGContextStrokePath(_context);
	}

	void ball(float x, float y, float radius, float alpha, bool cloud) override {
		const auto image = cloud ? _cloud : _snow;
		if (alpha <= 0.f || radius <= 0.f || !image) {
			return;
		}
		CGContextSetAlpha(_context, std::min(alpha, 1.f));
		CGContextDrawImage(_context, CGRectMake(x - radius, y - radius, radius * 2., radius * 2.), image);
		CGContextSetAlpha(_context, 1.);
	}

private:
	const CGContextRef _context;
	const CGImageRef _snow;
	const CGImageRef _cloud;
	CGMutablePathRef _path;

};

} // namespace

@implementation LuxSantaScene {
	CGSize _size;
	CGFloat _unit;
	CGFloat _detail;
	std::unique_ptr<Lux::Santa> _santa;
	CGImageRef _snow;
	CGImageRef _cloud;
	CGContextRef _before;
	CGContextRef _after;
	CGContextRef _glass;
}

- (instancetype)initWithSize:(CGSize)size unit:(CGFloat)unit {
	self = [super init];
	if (self != nil) {
		_size = size;
		_unit = unit;
		_santa = std::make_unique<Lux::Santa>(float(size.width / unit), float(size.height / unit));
		_snow = CreateBall(false);
		_cloud = CreateBall(true);
	}
	return self;
}

- (void)dealloc {
	CGImageRelease(_snow);
	CGImageRelease(_cloud);
	CGContextRelease(_before);
	CGContextRelease(_after);
	CGContextRelease(_glass);
}

- (double)gone {
	return _santa->gone();
}

- (double)all {
	return _santa->all();
}

- (CGContextRef)createPicture:(CGImageRef)image width:(int)width height:(int)height CF_RETURNS_RETAINED {
	const auto result = CreateCanvas(width, height);
	if (result) {
		const auto all = CGRectMake(0., 0., width, height);
		CGContextSetRGBFillColor(result, 0., 0., 0., 1.);
		CGContextFillRect(result, all);
		CGContextDrawImage(result, all, image);
	}
	return result;
}

- (void)setBefore:(CGImageRef)before after:(CGImageRef)after detail:(CGFloat)detail {
	CGContextRelease(_before);
	CGContextRelease(_after);
	CGContextRelease(_glass);
	const auto width = std::max(int(std::lround(_size.width / _unit * detail)), 1);
	const auto height = std::max(int(std::lround(_size.height / _unit * detail)), 1);
	_detail = width * _unit / _size.width;
	_before = [self createPicture:before width:width height:height];
	_after = [self createPicture:after width:width height:height];
	_glass = CreateCanvas(width, height);
}

- (CGFloat)pushAt:(double)time {
	return kPush * _santa->moment(float(time)).done * _unit;
}

- (CGPathRef)createRestAt:(double)time {
	const auto moment = _santa->moment(float(time));
	const auto result = CGPathCreateMutable();
	if (time >= _santa->gone()) {
		return result;
	} else if (moment.handX <= 0.f) {
		CGPathAddRect(result, nullptr, CGRectMake(0., 0., _size.width, _size.height));
		return result;
	}
	const auto h = _size.height / _unit;
	constexpr auto kSteps = 48;
	for (auto i = 0; i <= kSteps; ++i) {
		const auto y = h * i / kSteps;
		const auto u = (y - moment.handY) / h;
		const auto r = std::sqrt(1. + 9. * u * u);
		const auto slope = moment.sag * 9. * u / (r * h);
		const auto x = moment.handX
			- moment.sag * (r - 1.)
			- Lux::kArcBack * std::sqrt(1. + slope * slope);
		if (i) {
			CGPathAddLineToPoint(result, nullptr, x * _unit, y * _unit);
		} else {
			CGPathMoveToPoint(result, nullptr, x * _unit, y * _unit);
		}
	}
	// It ends not before the last point: the arc may be out of the screen already.
	const auto right = std::max(_size.width, CGFloat(moment.handX * _unit)) + 1.;
	CGPathAddLineToPoint(result, nullptr, right, _size.height);
	CGPathAddLineToPoint(result, nullptr, right, 0.);
	CGPathCloseSubpath(result);
	return result;
}

- (nullable CGImageRef)createGlassAt:(double)time {
	const auto moment = _santa->moment(float(time));
	if (!_before || !_after || !_glass || moment.handX <= 0.f || time >= _santa->gone()) {
		return nil;
	}
	const auto picture = [&](CGContextRef context) {
		return Lux::ArcPicture{
			static_cast<const uint32_t*>(CGBitmapContextGetData(context)),
			int(CGBitmapContextGetWidth(context)),
			int(CGBitmapContextGetHeight(context)),
			int(CGBitmapContextGetBytesPerRow(context) / 4),
			float(_detail),
		};
	};
	const auto before = picture(_before);
	const auto after = picture(_after);
	const auto to = static_cast<uint32_t*>(CGBitmapContextGetData(_glass));
	const auto width = int(CGBitmapContextGetWidth(_glass));
	const auto height = int(CGBitmapContextGetHeight(_glass));
	const auto stride = int(CGBitmapContextGetBytesPerRow(_glass) / 4);
	const auto unit = float(_detail);
	dispatch_apply(
		size_t((height + kGlassRows - 1) / kGlassRows),
		dispatch_get_global_queue(QOS_CLASS_USER_INTERACTIVE, 0),
		^(size_t part) {
			const auto from = int(part) * kGlassRows;
			Lux::DrawArc(to, width, height, stride, unit, before, after, moment, false, from, std::min(from + kGlassRows, height));
		});
	return CGBitmapContextCreateImage(_glass);
}

- (CGRect)teamFrameAt:(double)time {
	const auto t = float(time);
	if (!_santa->teamSeen(t)) {
		return CGRectNull;
	}
	auto x = 0.f;
	auto y = 0.f;
	_santa->teamPlace(t, x, y);
	return CGRectMake(
		(x - Lux::Santa::kTeamLeft) * _unit,
		(y - Lux::Santa::kTeamUp) * _unit,
		(Lux::Santa::kTeamLeft + Lux::Santa::kTeamRight) * _unit,
		(Lux::Santa::kTeamUp + Lux::Santa::kTeamDown) * _unit);
}

- (void)drawBehind:(CGContextRef)context time:(double)time {
	CGContextSaveGState(context);
	CGContextScaleCTM(context, _unit, _unit);
	auto painter = Painter(context, _snow, _cloud);
	_santa->drawBehind(painter, float(time));
	CGContextRestoreGState(context);
}

- (void)drawTeam:(CGContextRef)context time:(double)time {
	CGContextSaveGState(context);
	CGContextScaleCTM(context, _unit, _unit);
	auto painter = Painter(context, _snow, _cloud);
	_santa->drawTeam(painter, float(time));
	CGContextRestoreGState(context);
}

- (void)drawFront:(CGContextRef)context time:(double)time {
	CGContextSaveGState(context);
	CGContextScaleCTM(context, _unit, _unit);
	auto painter = Painter(context, _snow, _cloud);
	_santa->drawFront(painter, float(time));
	CGContextRestoreGState(context);
}

+ (NSInteger)shakeCount {
	return NSInteger(std::size(Lux::kSantaShakes));
}

+ (double)shakeTime:(NSInteger)index {
	return Lux::kSantaShakes[index].at;
}

+ (double)shakeStrength:(NSInteger)index {
	return Lux::kSantaShakes[index].strength;
}

@end
