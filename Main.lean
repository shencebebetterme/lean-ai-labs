import MiniGPU
import MiniTensor
import MiniFloat
import MiniAttention
import MiniCompiler
import MiniCollectives
import MiniAutodiff
import MiniKVCache

def main (args : List String) : IO UInt32 :=
  Gallery.run [
    MiniGPU.lesson,
    MiniTensor.lesson,
    MiniFloat.lesson,
    MiniAttention.lesson,
    MiniCompiler.lesson,
    MiniCollectives.lesson,
    MiniAutodiff.lesson,
    MiniKVCache.lesson] args
