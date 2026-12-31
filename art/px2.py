import re
p='../web/index.html';s=open(p).read()
css=open('px2.css').read();css=re.sub(r'(?<![\w#.])(-?\d*\.?\d+)u\b',lambda m:f'calc({m[1]}*var(--u))',css)
blk='<style id="px2">\n'+css+'</style>\n'
if '<style id="px2">' in s:s=re.sub(r'<style id="px2">.*?</style>\n',lambda m:blk,s,flags=re.S)
else:
    assert s.count('<nav aria-label="Main"')==1;s=s.replace('<nav aria-label="Main"',blk+'<nav aria-label="Main"')
open(p,'w').write(s)
