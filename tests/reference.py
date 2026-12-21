"""Record 1P fixtures from an unmodified local Pyxel_Keirin checkout.

Usage: python tests/reference.py PATH_TO_KEIRIN_PY OUTPUT_BIN
Only graphics/audio and hardware input are stubbed.
"""
import random
import runpy
import struct
import sys
from pathlib import Path
from types import ModuleType, SimpleNamespace

pyxel = ModuleType("pyxel")
pyxel.__getattr__ = lambda key: key
pyxel.sounds = [SimpleNamespace(speed=0) for _ in range(16)]
pyxel.play = lambda *args: None
sys.modules["pyxel"] = pyxel
source = runpy.run_path(sys.argv[1])
actions = ("in","out","follow","ease","sprint")
real_random = random.random


def buttons(mode, frame, rider):
    if mode == "rest": return 0
    if mode == "follow": return 4
    if mode == "dq": return 18
    if mode == "escape": return 4 if frame < 255 else (18 if frame<269 else (16 if frame<344 else 4))
    if mode == "defend": return 4 if frame < 260 else 16
    if mode == "attack": return 4 if frame < 600 else (18 if frame < 616 else 16)
    if mode == "press":
        return 4 if frame<230 else ((1,2,0,2,4,0,1,0,1,16,8,4)[(frame//3)%12])
    return (4,8,18,16,5,4,2,0,2,1,0,1,4)[(frame//9)%13]


def record(seed, index, mode, output):
    random.seed(seed)
    app = source["App"].__new__(source["App"])
    app.mode = 1
    app.to_title()
    queue = [r for line in app.lines for r in line]
    app.sel = queue[index].i
    app.keymaps = {1:{act:1<<i for i,act in enumerate(actions)}}
    app.start_race()
    app.state = "race"
    rolls,frames = [],[]
    def roll():
        rolls.append(real_random())
        return rolls[-1]
    random.random = roll
    types = ("NIGE","MAKURI","OIKOMI")
    output.write(struct.pack("<II",seed,index))
    for r in queue:
        output.write(struct.pack("<IIddd",r.num,types.index(r.type),r.max_sp,r.st_max,r.spurt_rem))
    held = 0
    pyxel.btn = lambda key: bool(key & held)
    pyxel.btnp = lambda key: bool(key & edge)
    while app.state == "race":
        assert app.frame < 2000
        next_held = buttons(mode,app.frame,app.player)
        edge = next_held & ~held
        held = next_held
        app.update_race()
        p = app.pacer
        state = [p.s,p.lane,p.v,p.active,p.gone,app.akaban_done,app.jan_done,app.last_lap_done,
                 app.cut_count,app.ch_lid if app.ch_lid is not None else -1,
                 app.front_lid if app.front_lid is not None else -1,app.next_ch_timer,
                 app.bell_next if app.bell_next is not None else -1,app.player_fin_frame,len(rolls)]
        state.extend(r.num for r in app.order())
        for r in app.riders:
            state.extend((r.s,r.lane,r.v,r.st,r.draft,r.side_draft,r.following,r.advancing,
                          r.adv_timer,r.hover_t,r.blocked,r.block_cd,r.stagger_t,r.stagger_anchor,
                          r.sprinting,r.climbing,r.finished,r.fin_key,r.dq))
        frames.append(struct.pack("<BB%dd"%len(state),held,edge,*state))
    random.random = real_random
    output.write(struct.pack("<II",len(rolls),len(frames)))
    output.write(struct.pack("<%dd"%len(rolls),*rolls))
    output.writelines(frames)
    print(seed,index,mode,app.frame,app.cut_count,[r.num for r in app.order()])


cases = [(11,0,"rest"),(12,1,"follow"),(13,2,"attack"),(14,3,"mix"),
         (15,4,"press"),(16,5,"attack"),(17,6,"escape"),(18,7,"follow"),
         (19,8,"press"),(20,0,"dq"),(21,0,"defend"),(22,1,"attack"),
         (23,6,"rest"),(24,0,"press"),(25,3,"follow"),(26,2,"mix")]
with Path(sys.argv[2]).open("wb") as output:
    output.write(struct.pack("<I",len(cases)))
    for case in cases:
        record(*case,output)
