#pragma once
#include <cstdint>
// Platform-independent policy: modifiers never toggle on a chord or autorepeat.
struct CreeRightShiftTap {
  bool down=false;
  bool armed=false;
  std::uint64_t pressed_at=0;
  void press(bool chord, std::uint64_t now=0) {
    if (!down) { down=true; armed=!chord; pressed_at=now; }
    else if (chord) armed=false;
  }
  void other_key(bool release) { if (!release) armed=false; }
  bool release(bool chord, std::uint64_t now=0) {
    const bool tap=down && armed && !chord && now>=pressed_at && now-pressed_at<500;
    reset(); return tap;
  }
  void reset() { down=false; armed=false; pressed_at=0; }
};
struct CreeTemporaryLanguage {
  int origin=-1;
  bool composed=false;
  bool active() const { return origin>=0; }
  bool toggle(bool current) {
    if (active()) { bool target=origin!=0; reset(); return target; }
    origin=current?1:0; composed=false; return !current;
  }
  bool should_restore(bool idle,bool commit,bool cancel,bool raw_boundary) {
    if (!active()) return false;
    if (!idle) composed=true;
    return idle && (commit||cancel||raw_boundary||composed);
  }
  void reset(){origin=-1;composed=false;}
};
inline bool CreeSameCaret(long l,long t,long r,long b,long pl,long pt,long pr,long pb) {
  return l==pl && t==pt && r==pr && b==pb;
}

// TSF may return an all-zero rectangle with S_OK when text is not visible.
// Zero-width carets and negative virtual-screen coordinates are legitimate.
inline bool CreeValidCaret(long l,long t,long r,long b) {
  return (l||t||r||b) && r>=l && b>=t;
}
struct CreeCandidateVisibility {
  bool position=false, requested=false;
  void reset(){position=false;requested=false;}
  void request(bool show){requested=show;if(!show)position=false;}
  void located(){position=true;}
  bool visible() const{return requested&&position;}
};

// A failed monitor query must not reset an already established scale to 96.
inline unsigned CreeStableDpi(unsigned previous,unsigned queried,bool valid){
  return valid&&queried ? queried : (previous?previous:96);
}

// Retain a last confirmed caret only during a short layout gap in the same
// live view and monitor. A new composition, focus change or cross-screen move
// must reset the lease. No keystroke waits or timers on the hot path.
struct CreeCaretLease {
  std::uintptr_t view=0, monitor=0;
  std::uint64_t confirmed=0;
  void reset(){view=monitor=0;confirmed=0;}
  void locate(std::uintptr_t v,std::uintptr_t m,std::uint64_t now){
    view=v;monitor=m;confirmed=now;
  }
  bool may_hold(std::uintptr_t v,std::uintptr_t m,std::uint64_t now) const {
    return view&&monitor&&v==view&&m==monitor&&now>=confirmed&&now-confirmed<=120;
  }
};
inline bool CreeNearCaret(long l,long t,long r,long b,long pl,long pt,long pr,long pb) {
  const auto withinTolerance=[](long a,long z){const auto delta=static_cast<std::int64_t>(a)-z;return delta>=-2&&delta<=2;};
  return withinTolerance(l,pl)&&withinTolerance(t,pt)&&withinTolerance(r,pr)&&withinTolerance(b,pb);
}
