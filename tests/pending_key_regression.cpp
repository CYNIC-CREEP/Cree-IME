#include <CreePendingKey.h>
#include <cassert>
#include <iostream>
int main(){
 CreePendingKey k;
 k.remember(65,123,0x001e0001u);
 assert(k.matches(65,123,0x001e0001u));
 assert(k.matches(65,123,0x001e0002u));
 assert(!k.matches(66,123,0x001e0001u));
 assert(!k.matches(65,124,0x001e0001u));
 assert(!k.matches(65,123,0x401e0001u));
 assert(!k.matches(65,123,0x801e0001u));
 assert(!k.matches(65,123,0x011e0001u));
 k.remember(16,123,0xC0360001u);
 assert(k.matches(16,123,0xC0360002u));
 assert(!k.matches(16,123,0xC02A0001u));
 std::cout<<"PASS: 9 pending TSF key identity assertions\n";
}
