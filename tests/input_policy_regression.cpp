#include <CreeInputPolicy.h>
#include <cassert>
#include <iostream>
int main(){
 CreeRightShiftTap tap;
 assert(!tap.release(false)); tap.press(false); tap.press(false); assert(tap.release(false));
 tap.press(false); tap.other_key(false); assert(!tap.release(false));
 tap.press(true); assert(!tap.release(false)); tap.press(false);tap.reset();assert(!tap.release(false));
 tap.press(false);tap.other_key(true);assert(tap.release(false));
 CreeTemporaryLanguage temp;
 assert(temp.toggle(false)); assert(temp.active());assert(!temp.should_restore(true,false,false,false));
 assert(!temp.should_restore(false,false,false,false));assert(temp.should_restore(true,true,false,false));
 assert(!temp.toggle(true));assert(!temp.active());
 assert(!temp.toggle(true));assert(!temp.should_restore(false,false,false,false));assert(temp.should_restore(true,false,true,false));
 assert(temp.toggle(false));assert(!temp.active());
 assert(temp.toggle(false));assert(temp.should_restore(true,false,false,true));
 temp.reset();assert(!temp.should_restore(true,true,true,true));
 assert(CreeSameCaret(1,2,3,4,1,2,3,4));assert(!CreeSameCaret(1,2,3,4,1,2,3,5));
 std::cout<<"PASS: shift tap, temporary language and caret equality\n";
}
