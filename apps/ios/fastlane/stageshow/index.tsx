import { Phone, Stage } from "../../kit";
import "./shot.css";

// Montessori Keyboard's App Store screenshots: a caption over a real
// simulator capture, in the kit's iPhone (or an iPad drawn to the same
// band-and-glass build), whole on a maple ground with one gutter round the
// sides and the foot. The screens are untouched captures of a Debug build's
// `-screen` views; only the iPhone's status bar is the Phone's own.
//
// Stage sizes are the store's sizes in points: the iPhone 6.9" set is
// 440 × 956 (shot at 3x, 1320 × 2868), the iPad 13" set 1032 × 1376 (2x,
// 2064 × 2752).

export type Device = "iphone" | "ipad";
export type Screen = "pad" | "welcome" | "settings";

const CAPTIONS: Record<Screen, [string, string]> = {
  pad: ["The moveable alphabet,", "in every app"],
  welcome: ["Blue vowels,", "red consonants"],
  settings: ["Set up by grown-ups,", "simple for children"],
};

// What sits behind the status bar in each capture, so the Phone's own
// status bar reads over the app's real surface: Palette.page on the Pad and
// Settings, Palette.paper on the setup pages
const SURFACE: Record<Screen, string> = { pad: "#F6F1E7", welcome: "#FBF8F2", settings: "#F6F1E7" };

const LAYOUT = {
  // Caption top and the one gutter, both in stage points. The device's
  // width follows: it fills the room between the caption and the gutter
  iphone: { w: 440, h: 956, captionTop: 52, gutter: 40, deviceTop: 170 },
  ipad: { w: 1032, h: 1376, captionTop: 84, gutter: 112, deviceTop: 300 },
};

// iPhone screen in points (the kit's Phone), and iPad Pro 13" (M5) in points
const IPHONE = { w: 402, h: 874, edge: 13 };
const IPAD = { w: 1032, h: 1376, band: 3, glass: 22, r: 30 };

// One example for the whole set: `?capture=mk-appstore&shot=iphone-pad`
export default function AppStoreShot() {
  const [device, screen] = (new URLSearchParams(location.search).get("shot") ?? "iphone-pad").split(
    "-",
  ) as [Device, Screen];
  return <Shot device={device} screen={screen} />;
}

export function Shot({ device, screen }: { device: Device; screen: Screen }) {
  const L = LAYOUT[device];
  const src = new URL(`./assets/${device}-${screen}.png`, import.meta.url).href;
  const [one, two] = CAPTIONS[screen];
  const room = L.h - L.gutter - L.deviceTop;
  if (device === "iphone") {
    const width = Math.round((room * (IPHONE.w + IPHONE.edge * 2)) / (IPHONE.h + IPHONE.edge * 2));
    return (
      <Stage width={L.w} height={L.h} className="mk-shot" play="once">
        {() => (
          <>
            <div className="mk-caption" style={{ top: L.captionTop, fontSize: 34 }}>
              <div>{one}</div>
              <div>{two}</div>
            </div>
            <Phone
              width={width}
              className="mk-device"
              style={{ top: L.deviceTop, left: (L.w - width) / 2 }}
              wallpaper={`url(${src}) center top / 100% auto no-repeat`}
            >
              {/* The capture's own status bar, under the Phone's */}
              <span className="mk-status-cover" style={{ background: SURFACE[screen] }} />
            </Phone>
          </>
        )}
      </Stage>
    );
  }
  const outerH = IPAD.h + (IPAD.band + IPAD.glass) * 2;
  const outerW = IPAD.w + (IPAD.band + IPAD.glass) * 2;
  const s = room / outerH;
  const width = outerW * s;
  return (
    <Stage width={L.w} height={L.h} className="mk-shot" play="once">
      {() => (
        <>
          <div className="mk-caption" style={{ top: L.captionTop, fontSize: 64 }}>
            <div>{one}</div>
            <div>{two}</div>
          </div>
          <div
            className="mk-device mk-ipad"
            style={{
              top: L.deviceTop,
              left: (L.w - width) / 2,
              width,
              height: room,
              padding: IPAD.band * s,
              borderRadius: (IPAD.r + IPAD.band + IPAD.glass) * s,
            }}
          >
            <div
              className="mk-ipad__glass"
              style={{ padding: IPAD.glass * s, borderRadius: (IPAD.r + IPAD.glass) * s }}
            >
              <img
                className="mk-ipad__screen"
                src={src}
                alt=""
                style={{ borderRadius: IPAD.r * s }}
              />
            </div>
          </div>
        </>
      )}
    </Stage>
  );
}
