# 把几张截图拼成一张：python sheet.py 输出.jpg 图1 图2 ...
import sys
from PIL import Image
out, *fs = sys.argv[1:]
o = Image.new('RGB', (1920, 540 * ((len(fs) + 1) // 2)))
for i, f in enumerate(fs): o.paste(Image.open(f).convert('RGB').resize((960, 540)), ((i % 2) * 960, (i // 2) * 540))
o.save(out, quality=90)
