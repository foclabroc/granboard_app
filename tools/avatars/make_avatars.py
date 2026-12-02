"""Avatars ajoutés en v0.6.43 (même style que les 16 premiers : rond sombre +
dessin vectoriel). Usage : python3 tools/avatars/make_avatars.py assets/avatars
(rsvg-convert nécessaire). Ne régénère que les avatars listés dans ART."""
import os
import subprocess
import sys

HEAD = '''<svg xmlns="http://www.w3.org/2000/svg" width="256" height="256" viewBox="0 0 256 256">
<defs>
<radialGradient id="bg" cx="50%" cy="38%" r="62%"><stop offset="0" stop-color="#2c2f3e"/><stop offset="1" stop-color="#15171f"/></radialGradient>
<filter id="glow" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="6" result="b"/><feMerge><feMergeNode in="b"/><feMergeNode in="SourceGraphic"/></feMerge></filter>
<filter id="sh" x="-30%" y="-30%" width="160%" height="160%"><feDropShadow dx="0" dy="5" stdDeviation="5" flood-color="#000" flood-opacity=".55"/></filter>
<linearGradient id="gold" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#ffe08a"/><stop offset=".55" stop-color="#e2ad34"/><stop offset="1" stop-color="#a8761a"/></linearGradient>
<linearGradient id="silver" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#ffffff"/><stop offset="1" stop-color="#9aa3b5"/></linearGradient>
<linearGradient id="red" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#ff6b5e"/><stop offset="1" stop-color="#c0262b"/></linearGradient>
<linearGradient id="green" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#6be07e"/><stop offset="1" stop-color="#1d8a3c"/></linearGradient>
<linearGradient id="blue" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#7fd3ff"/><stop offset="1" stop-color="#1e6fe0"/></linearGradient>
<linearGradient id="purple" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#c79bff"/><stop offset="1" stop-color="#6a2fd0"/></linearGradient>
</defs>
<rect width="256" height="256" fill="#222"/>
<circle cx="128" cy="128" r="124" fill="url(#bg)"/>
<circle cx="128" cy="128" r="112" fill="none" stroke="#ffffff" stroke-opacity=".05" stroke-width="2"/>
'''

# Petite fléchette réutilisable (pointe en (0,0), vers le bas-gauche).
def dart(x, y, angle, s=1.0):
    return f'''<g transform="translate({x} {y}) rotate({angle}) scale({s})" filter="url(#sh)">
<rect x="-2" y="-40" width="4" height="40" fill="#cfd6e3"/>
<rect x="-5" y="-78" width="10" height="40" rx="3" fill="#8a8f9c"/>
<rect x="-5" y="-70" width="10" height="4" fill="#5d6270"/><rect x="-5" y="-60" width="10" height="4" fill="#5d6270"/><rect x="-5" y="-50" width="10" height="4" fill="#5d6270"/>
<rect x="-1.5" y="-96" width="3" height="20" fill="#333"/>
<path d="M0 -96 L-16 -122 L-2 -112 Z M0 -96 L16 -122 L2 -112 Z" fill="#e5332f"/>
</g>'''

ART = {
    'rocket': '''
<g filter="url(#sh)" transform="rotate(35 128 128)">
<path d="M128 34 C158 62 164 112 156 160 L100 160 C92 112 98 62 128 34 Z" fill="url(#silver)"/>
<path d="M128 34 C140 46 148 60 152 76 L104 76 C108 60 116 46 128 34 Z" fill="url(#red)"/>
<circle cx="128" cy="108" r="16" fill="#1e6fe0" stroke="#e8edf5" stroke-width="6"/>
<path d="M100 132 L74 172 L102 162 Z M156 132 L182 172 L154 162 Z" fill="url(#red)"/>
<rect x="110" y="158" width="36" height="10" rx="3" fill="#6d7385"/>
<path d="M114 170 Q128 222 142 170 Z" fill="#ffb02e" filter="url(#glow)"/>
<path d="M120 170 Q128 200 136 170 Z" fill="#fff3b0"/>
</g>''',
    'star': '''
<path filter="url(#glow)" d="M128 36 L152 98 L218 100 L166 140 L184 204 L128 166 L72 204 L90 140 L38 100 L104 98 Z" fill="url(#gold)" stroke="#fff2b8" stroke-width="3" stroke-linejoin="round"/>
<path d="M128 70 L142 106 L180 108 L150 130 L160 166 L128 144 Z" fill="#fff" opacity=".22"/>''',
    'gem': '''
<g filter="url(#glow)">
<path d="M78 70 L178 70 L214 112 L128 214 L42 112 Z" fill="#20b6e8"/>
<path d="M78 70 L104 112 L42 112 Z" fill="#7fe3ff"/>
<path d="M78 70 L178 70 L152 112 L104 112 Z" fill="#b8f1ff"/>
<path d="M178 70 L214 112 L152 112 Z" fill="#4fd0f5"/>
<path d="M42 112 L104 112 L128 214 Z" fill="#1588c4"/>
<path d="M104 112 L152 112 L128 214 Z" fill="#35c3ef"/>
<path d="M152 112 L214 112 L128 214 Z" fill="#0f6fa8"/>
</g>
<path d="M96 80 L120 80 L108 100 Z" fill="#fff" opacity=".7"/>''',
    'dice': '''
<g filter="url(#sh)">
<rect x="46" y="70" width="96" height="96" rx="18" fill="#f4f1ea" transform="rotate(-14 94 118)"/>
<g transform="rotate(-14 94 118)" fill="#c0262b"><circle cx="70" cy="94" r="9"/><circle cx="94" cy="118" r="9"/><circle cx="118" cy="142" r="9"/></g>
<rect x="116" y="96" width="96" height="96" rx="18" fill="url(#red)" transform="rotate(16 164 144)"/>
<g transform="rotate(16 164 144)" fill="#fff"><circle cx="140" cy="120" r="9"/><circle cx="188" cy="120" r="9"/><circle cx="140" cy="168" r="9"/><circle cx="188" cy="168" r="9"/><circle cx="164" cy="144" r="9"/></g>
</g>''',
    'clover': '''
<g filter="url(#sh)" fill="url(#green)">
<circle cx="102" cy="96" r="34"/><circle cx="154" cy="96" r="34"/><circle cx="102" cy="148" r="34"/><circle cx="154" cy="148" r="34"/>
</g>
<g fill="none" stroke="#0f5a26" stroke-width="4" opacity=".6"><path d="M128 122 L102 96 M128 122 L154 96 M128 122 L102 148 M128 122 L154 148"/></g>
<path d="M128 122 Q136 180 162 214" fill="none" stroke="#1d8a3c" stroke-width="10" stroke-linecap="round"/>
<circle cx="92" cy="86" r="10" fill="#fff" opacity=".25"/>''',
    'eightball': '''
<circle cx="128" cy="128" r="84" fill="#0d0e12" filter="url(#sh)"/>
<circle cx="128" cy="128" r="84" fill="none" stroke="#3a3d4a" stroke-width="3"/>
<ellipse cx="98" cy="88" rx="30" ry="18" fill="#fff" opacity=".18" transform="rotate(-30 98 88)"/>
<circle cx="128" cy="124" r="40" fill="#f7f5ef"/>
<text x="128" y="148" text-anchor="middle" font-family="Barlow Condensed, Arial" font-weight="800" font-size="66" fill="#0d0e12">8</text>''',
    'ghost': '''
<path filter="url(#glow)" d="M60 200 L60 116 C60 72 92 44 128 44 C164 44 196 72 196 116 L196 200 L174 184 L151 204 L128 184 L105 204 L82 184 Z" fill="#eef1ff"/>
<ellipse cx="104" cy="118" rx="14" ry="20" fill="#1b1d29"/><ellipse cx="152" cy="118" rx="14" ry="20" fill="#1b1d29"/>
<circle cx="108" cy="110" r="5" fill="#fff"/><circle cx="156" cy="110" r="5" fill="#fff"/>
<ellipse cx="128" cy="160" rx="12" ry="14" fill="#1b1d29"/>''',
    'alien': '''
<path filter="url(#glow)" d="M128 40 C180 40 204 80 200 118 C196 160 160 206 128 212 C96 206 60 160 56 118 C52 80 76 40 128 40 Z" fill="url(#green)"/>
<path d="M78 112 C92 100 116 108 118 132 C104 146 80 138 78 112 Z" fill="#0b0d12"/>
<path d="M178 112 C164 100 140 108 138 132 C152 146 176 138 178 112 Z" fill="#0b0d12"/>
<ellipse cx="96" cy="116" rx="7" ry="4" fill="#fff" opacity=".7"/><ellipse cx="160" cy="116" rx="7" ry="4" fill="#fff" opacity=".7"/>
<path d="M114 176 Q128 184 142 176" fill="none" stroke="#0b3d1b" stroke-width="4" stroke-linecap="round"/>''',
    'medal': '''
<g filter="url(#sh)">
<path d="M88 34 L118 34 L140 110 L114 118 Z" fill="#1e6fe0"/><path d="M168 34 L138 34 L116 110 L142 118 Z" fill="#c0262b"/>
<circle cx="128" cy="160" r="58" fill="url(#gold)" stroke="#8a5e12" stroke-width="4"/>
<circle cx="128" cy="160" r="44" fill="none" stroke="#fff2b8" stroke-width="3" opacity=".7"/>
<text x="128" y="182" text-anchor="middle" font-family="Barlow Condensed, Arial" font-weight="800" font-size="60" fill="#7a4f0c">1</text>
</g>''',
    'heart': '''
<path filter="url(#glow)" d="M128 210 C70 166 44 136 44 102 C44 72 68 52 94 52 C110 52 122 60 128 74 C134 60 146 52 162 52 C188 52 212 72 212 102 C212 136 186 166 128 210 Z" fill="url(#red)"/>
<ellipse cx="88" cy="94" rx="18" ry="12" fill="#fff" opacity=".35" transform="rotate(-35 88 94)"/>
''' + dart(146, 120, -50, .95),
    'moon': '''
<path filter="url(#glow)" d="M150 44 C104 50 72 88 72 132 C72 178 108 214 154 214 C176 214 196 206 210 192 C150 196 112 152 120 100 C124 76 134 58 150 44 Z" fill="url(#gold)"/>
<g fill="#fff2b8"><path d="M182 70 l5 12 12 5 -12 5 -5 12 -5 -12 -12 -5 12 -5 Z"/><path d="M196 128 l3 7 7 3 -7 3 -3 7 -3 -7 -7 -3 7 -3 Z"/><path d="M160 104 l2.5 6 6 2.5 -6 2.5 -2.5 6 -2.5 -6 -6 -2.5 6 -2.5 Z"/></g>''',
    'ninja': '''
<g filter="url(#sh)">
<circle cx="128" cy="134" r="78" fill="#1c1e28"/>
<rect x="52" y="108" width="152" height="44" rx="10" fill="#f0c9a0"/>
<ellipse cx="100" cy="132" rx="13" ry="9" fill="#14161e"/><ellipse cx="156" cy="132" rx="13" ry="9" fill="#14161e"/><circle cx="104" cy="129" r="3" fill="#fff"/><circle cx="160" cy="129" r="3" fill="#fff"/><path d="M80 116 L118 124 M176 116 L138 124" stroke="#14161e" stroke-width="6" stroke-linecap="round"/>
<rect x="44" y="84" width="168" height="18" rx="6" fill="url(#red)"/>
<path d="M206 92 Q226 104 222 130 L210 104 Z M206 92 Q232 92 236 112 L214 100 Z" fill="#c0262b"/>
</g>''',
    'shark': '''
<g filter="url(#sh)">
<path d="M34 138 C70 96 150 90 196 112 L226 84 L216 128 L230 168 L196 144 C152 168 74 170 34 138 Z" fill="url(#blue)"/>
<path d="M116 98 L138 52 L150 102 Z" fill="#2a7fe3"/>
<path d="M40 140 C80 162 150 162 194 142 C150 150 84 152 40 140 Z" fill="#e8f2ff"/>
<circle cx="70" cy="126" r="6" fill="#0b0d12"/>
<path d="M46 144 l8 -6 6 8 6 -8 6 8 6 -8 6 8" fill="none" stroke="#fff" stroke-width="3"/>
</g>''',
    'joker': '''
<g filter="url(#sh)">
<rect x="68" y="44" width="120" height="168" rx="14" fill="#f7f5ef" transform="rotate(-8 128 128)"/>
<g transform="rotate(-8 128 128)">
<path d="M88 118 L104 76 L128 108 L152 76 L168 118 Z" fill="url(#purple)"/>
<circle cx="104" cy="74" r="8" fill="url(#gold)"/><circle cx="152" cy="74" r="8" fill="url(#gold)"/>
<circle cx="128" cy="140" r="26" fill="#f0c9a0"/>
<path d="M114 148 Q128 160 142 148" fill="none" stroke="#c0262b" stroke-width="4" stroke-linecap="round"/>
<circle cx="118" cy="134" r="3.5" fill="#222"/><circle cx="138" cy="134" r="3.5" fill="#222"/>
<text x="84" y="70" font-family="Barlow Condensed, Arial" font-weight="800" font-size="22" fill="#6a2fd0">J</text>
<text x="128" y="196" text-anchor="middle" font-family="Barlow Condensed, Arial" font-weight="800" font-size="20" fill="#6a2fd0">JOKER</text>
</g></g>''',
}


def main(out):
    for name, body in ART.items():
        svg = HEAD + body + '\n</svg>'
        src = f'/tmp/av_{name}.svg'
        png = f'/tmp/av_{name}.png'
        open(src, 'w').write(svg)
        subprocess.run(['rsvg-convert', '-w', '256', '-h', '256', src, '-o', png], check=True)
        from PIL import Image
        Image.open(png).convert('RGB').save(os.path.join(out, name + '.jpg'), quality=90)
        print(name)


if __name__ == '__main__':
    main(sys.argv[1] if len(sys.argv) > 1 else 'assets/avatars')
