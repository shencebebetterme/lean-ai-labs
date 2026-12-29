import MiniCollectives

def main (args : List String) : IO UInt32 :=
  Gallery.run [MiniCollectives.lesson] args
