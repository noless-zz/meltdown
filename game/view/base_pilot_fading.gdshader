shader_type spatial;

// A teammate in a home base who comes, goes or is too near (#3298): a share of his
// dots is left out. A see-through body would show its far side through its near one.

#define FADING
#include "res://view/base_pilot.gdshaderinc"
