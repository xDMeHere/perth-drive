#!/bin/zsh
# usage: compare.sh <python-with-pillow> <render_dir>  -> photo above, model below
"$1" - "$2" "$(cd "$(dirname "$0")/.." && pwd)" <<'P'
import sys
from PIL import Image
R=sys.argv[2]+'/';S=sys.argv[1]+'/'
for r,p in(('day','skyline_2024-01'),('kp','kingspark_2019'),('pano','cbd_2025-07')):
  try:a=Image.open(S+r+'.png').convert('RGB')
  except FileNotFoundError:continue
  b=Image.open(R+'references/photos/'+p+'.jpg').convert('RGB').resize(a.size);o=Image.new('RGB',(a.width,a.height*2));o.paste(b,(0,0));o.paste(a,(0,a.height));o.save(S+'cmp_'+r+'.png')
P
