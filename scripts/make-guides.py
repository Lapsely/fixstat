#!/usr/bin/env python3
"""Writes the repair guides of the project site (docs/guides/, Turkish in docs/guides/tr/) from the
texts below, and refreshes docs/sitemap.xml. Thresholds and menu names must match the app
(DrainReport, SensorCheck, FanCheck, PartCheck; App/Localizable.xcstrings). No dependencies beyond
Python 3. The site address is SITE in make-model-pages.py.

    python3 scripts/make-guides.py
"""
import importlib.util
import json
import os
import sys

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("model_pages", os.path.join(HERE, "make-model-pages.py"))
site = importlib.util.module_from_spec(spec)
spec.loader.exec_module(site)
SITE, e = site.SITE, site.e
OUT = os.path.join(site.ROOT, "docs", "guides")
UPDATED = "2026-12-23"
DOWNLOAD = "https://github.com/Lapsely/fixstat/releases/latest/download/FixStat.dmg"

STYLE = site.STYLE + """
  .article { max-width: 760px; }
  .article p, .article li { font-size: 17px; }
  .article li { margin: 6px 0; }
  .article h2 { font-size: 24px; margin-top: 40px; }
  .short { background: var(--surface); border: 1px solid var(--line); border-radius: 12px; padding: 4px 18px; margin: 18px 0; }
  pre { background: var(--code); border-radius: 10px; padding: 12px 14px; overflow-x: auto; font-size: 14px; }
  pre code { background: none; padding: 0; }
  figure { margin: 20px 0; }
  figure img { width: 100%; height: auto; border-radius: 12px; border: 1px solid var(--line); }
  figcaption { color: var(--muted); font-size: 14px; margin-top: 6px; }
"""

UI = {
    "en": {"guides": "Guides", "short": "In short", "more": "More guides", "updated": "Updated", "other": "Türkçe",
           "tool": "FixStat is a free, open-source Mac diagnostics app. It only reads: it never changes fan speeds or "
                   "other hardware settings, and it collects no data.",
           "get": "Download FixStat", "install": "Install steps", "models": "Mac models",
           "installURL": "https://github.com/Lapsely/fixstat/blob/main/INSTALL.md",
           "indexTitle": "Mac troubleshooting guides – FixStat", "indexHead": "Mac troubleshooting guides",
           "indexLead": "How to narrow down common MacBook faults, step by step: what to check first, what the readings "
                        "mean and when the problem is on the board."},
    "tr": {"guides": "Rehberler", "short": "Kısaca", "more": "Diğer rehberler", "updated": "Güncellendi", "other": "English",
           "tool": "FixStat ücretsiz, açık kaynaklı bir Mac teşhis uygulamasıdır. Yalnızca okur: fan devrini ya da başka bir "
                   "donanım ayarını değiştirmez, veri toplamaz.",
           "get": "FixStat'i indir", "install": "Kurulum adımları", "models": "Mac modelleri",
           "installURL": "https://github.com/Lapsely/fixstat/blob/main/INSTALL.tr.md",
           "indexTitle": "Mac arıza rehberleri – FixStat", "indexHead": "Mac arıza rehberleri",
           "indexLead": "Sık görülen MacBook arızaları adım adım nasıl daraltılır: önce neye bakılır, değerler ne anlatır, "
                        "sorun ne zaman karttadır."},
}


def figure(lang, caption):
    return (f'<figure><img src="{{root}}screenshots/{lang}/sensor-check.png" alt="{e(caption)}" width="1360" height="940" '
            f'loading="lazy"><figcaption>{e(caption)}</figcaption></figure>')


GUIDES = [
    {
        "en": {
            "slug": "macbook-fan-always-full-speed",
            "title": "MacBook fan always at full speed: how to find the cause",
            "description": "MacBook fan loud all the time, even when the Mac is cool? How to tell load and dust from a missing "
                           "temperature sensor, a bad fan or a fault in the fan circuit.",
            "short": "<p>If the Mac is <strong>hot</strong>, look for load, dust or poor cooling. If it is <strong>cool</strong> and "
                     "the fan still roars, the usual suspects are a temperature sensor the Mac cannot read, the fan or its "
                     "circuit, or a battery or charging fault.</p>",
            "body": """
<h2>1. Is the Mac really busy?</h2>
<p>Open <strong>Activity Monitor › CPU</strong> and sort by % CPU. A video export, a browser tab gone wild or Spotlight
indexing after an update are normal reasons for a loud fan. Quit the process and wait a few minutes.</p>
<p>If <code>kernel_task</code> is at the top, read <a href="{kernel}">the kernel_task guide</a>: it is usually a symptom, not the cause.</p>

<h2>2. Hot or cool?</h2>
<p>This one question splits the problem in two. Look at the CPU temperature and the fan speed together, with nothing heavy running.</p>
<div class="card"><table>
<tr><th>CPU temperature</th><th>Fan</th><th>Points to</th></tr>
<tr><td>High, with load</td><td>Fast</td><td>Normal, or the cooling is weak: dust, dried thermal paste, blocked vents</td></tr>
<tr><td>High, without load</td><td>Fast</td><td>Bad contact between heatsink and chip, blocked cooling, or a hidden process</td></tr>
<tr><td>Low (below about 65 °C)</td><td>Near its maximum</td><td>A missing or broken sensor, a battery or adapter fault, or the fan circuit</td></tr>
</table></div>

<h2>3. Reset the SMC (Intel only)</h2>
<p>On Intel Macs an SMC reset is quick and can clear a stuck state. Apple lists the key combinations for each type of Mac in
<a href="https://support.apple.com/en-us/102605">Reset the SMC of your Mac</a>. Macs with Apple silicon have no separate reset: a
restart does it. If the fan is loud again right after the reset, it is most likely hardware.</p>

<h2>4. Run Apple Diagnostics</h2>
<p>Disconnect everything except power. On Apple silicon hold the power button until the startup options appear, then press
<strong>Command-D</strong>. On Intel, hold <strong>D</strong> while starting. Codes that begin with <code>PPF</code> are about the
fan. A clean result does not rule out a sensor or board fault.</p>

<h2>5. Compare the fan with what the Mac asks for</h2>
<p>The SMC gives every fan a target speed. The real speed should follow it within a few hundred rpm. That comparison tells you
where to look:</p>
<ul>
<li><strong>Target high, fan high:</strong> the fan obeys. Something makes the SMC ask for full speed, so check the sensors next.</li>
<li><strong>Target high, fan slow or stopped:</strong> a worn, dirty or blocked fan, or its connector.</li>
<li><strong>Target low, fan at full speed:</strong> the SMC has lost control of the fan. Suspect the fan's control (PWM) line, its
connector or the drive circuit on the board.</li>
</ul>
<p>A real example of the last case: a 13-inch MacBook Pro M1 with liquid damage ran its fan at 7,500 rpm while the SMC asked for 0.</p>
<p>In FixStat: <strong>Tools › Hardware check › Fans</strong> loads the CPU and GPU for 90 seconds and checks whether every fan
follows its target.</p>

<h2>6. Check the temperature sensors</h2>
<p>When a sensor is missing, the SMC cannot know how hot that part is, and it plays safe with a fast fan. This is common after a
repair: a flex cable that is not seated, a damaged connector, a missing sensor on the board.</p>
<p>In FixStat: <strong>Tools › Hardware check › Temperature sensors</strong> watches every sensor, with an optional load, and lists the
ones that look open, shorted, frozen or missing.</p>
{figure}

<h2>7. Battery and adapter</h2>
<p>A failing or disconnected battery can also make a Mac slow with a loud fan. Check the battery condition in
<strong>System Settings › Battery</strong> and try another known-good adapter.</p>

<h2>When to stop</h2>
<p>If the Mac has been in contact with liquid, shut it down and do not charge it: corrosion continues while it is powered. A fan at
full speed on a cool Mac is not dangerous by itself, but the missing sensor behind it can hide real overheating.</p>
""",
            "caption": "FixStat's temperature sensor check, shown with two simulated faults",
        },
        "tr": {
            "slug": "macbook-fani-surekli-tam-devirde",
            "title": "MacBook fanı sürekli tam devirde: sebebi nasıl bulunur?",
            "description": "MacBook fanı Mac serinken bile hep yüksek mi çalışıyor? Yük ve tozu, okunmayan sıcaklık sensöründen, "
                           "bozuk fandan ve fan devresi arızasından ayırmanın yolu.",
            "short": "<p>Mac <strong>sıcaksa</strong> yük, toz ya da zayıf soğutma arayın. Mac <strong>serin</strong> olduğu hâlde fan "
                     "bağırıyorsa olağan şüpheliler şunlardır: okunamayan bir sıcaklık sensörü, fanın kendisi ya da devresi, pil "
                     "veya şarj arızası.</p>",
            "body": """
<h2>1. Mac gerçekten meşgul mü?</h2>
<p><strong>Etkinlik Monitörü › CPU</strong> sekmesini açıp % CPU sütununa göre sıralayın. Video dışa aktarma, kontrolden çıkmış bir
tarayıcı sekmesi ya da güncelleme sonrası Spotlight dizinlemesi fanı normal olarak hızlandırır. İşlemi kapatıp birkaç dakika bekleyin.</p>
<p>En üstte <code>kernel_task</code> varsa <a href="{kernel}">kernel_task rehberine</a> bakın: o çoğu zaman sebep değil, belirtidir.</p>

<h2>2. Sıcak mı, serin mi?</h2>
<p>Bu tek soru sorunu ikiye böler. Ağır bir iş çalışmıyorken CPU sıcaklığına ve fan devrine birlikte bakın.</p>
<div class="card"><table>
<tr><th>CPU sıcaklığı</th><th>Fan</th><th>Neyi gösterir</th></tr>
<tr><td>Yüksek, yük var</td><td>Hızlı</td><td>Normal ya da soğutma zayıf: toz, kurumuş termal macun, kapanmış havalandırma</td></tr>
<tr><td>Yüksek, yük yok</td><td>Hızlı</td><td>Soğutucu çipe iyi oturmuyor, soğutma tıkalı ya da arkada gizli bir işlem var</td></tr>
<tr><td>Düşük (yaklaşık 65 °C altı)</td><td>Azamiye yakın</td><td>Eksik ya da bozuk sensör, pil veya adaptör arızası, fan devresi</td></tr>
</table></div>

<h2>3. SMC sıfırlama (yalnızca Intel)</h2>
<p>Intel Mac'lerde SMC sıfırlamak kısa sürer ve takılı kalmış bir durumu temizleyebilir. Her Mac türünün tuş birleşimi Apple'ın
<a href="https://support.apple.com/tr-tr/102605">SMC sıfırlama sayfasında</a> yazıyor. Apple Silicon Mac'lerde ayrı bir sıfırlama yoktur,
yeniden başlatmak yeterlidir. Sıfırlamanın hemen ardından fan yine bağırıyorsa sorun büyük olasılıkla donanımdadır.</p>

<h2>4. Apple Tanılama'yı çalıştırın</h2>
<p>Güç kablosu dışında her şeyi çıkarın. Apple Silicon'da başlangıç seçenekleri gelene kadar güç düğmesini basılı tutun, sonra
<strong>Command-D</strong>'ye basın. Intel'de açılırken <strong>D</strong> tuşunu basılı tutun. <code>PPF</code> ile başlayan kodlar fanla
ilgilidir. Temiz bir sonuç, sensör ya da kart arızası olmadığını kanıtlamaz.</p>

<h2>5. Fanı, Mac'in istediği devirle karşılaştırın</h2>
<p>SMC her fana bir hedef devir verir. Gerçek devir bu hedefi birkaç yüz devir farkla izlemelidir. Karşılaştırma nereye
bakacağınızı söyler:</p>
<ul>
<li><strong>Hedef yüksek, fan hızlı:</strong> fan söyleneni yapıyor. Bir şey SMC'ye tam devir istetiyor, sıradaki adım sensörler.</li>
<li><strong>Hedef yüksek, fan yavaş ya da duruyor:</strong> fan aşınmış, tozlu ya da sıkışmış, veya konnektörü sorunlu.</li>
<li><strong>Hedef düşük, fan tam devirde:</strong> SMC fanın kontrolünü kaybetmiş. Fanın kontrol (PWM) hattından, konnektöründen ya da
karttaki sürücü devresinden şüphelenin.</li>
</ul>
<p>Son duruma gerçek bir örnek: sıvı teması olan 13 inç MacBook Pro M1'de SMC 0 devir isterken fan 7.500 devirde dönüyordu.</p>
<p>FixStat'te <strong>Araçlar › Donanım kontrolü › Fanlar</strong> testi CPU ile GPU'yu 90 saniye yükler ve her fanın hedefini izleyip
izlemediğine bakar.</p>

<h2>6. Sıcaklık sensörlerini kontrol edin</h2>
<p>Bir sensör okunamadığında SMC o parçanın ne kadar ısındığını bilemez ve işi sağlama alıp fanı hızlandırır. Tamir sonrasında sık
görülür: tam oturmamış bir flex, hasarlı bir konnektör, kartta eksik bir sensör.</p>
<p>FixStat'te <strong>Araçlar › Donanım kontrolü › Sıcaklık sensörleri</strong> tüm sensörleri, isterseniz yük altında da izler; açık devre,
kısa devre, donmuş ya da eksik görünenleri listeler.</p>
{figure}

<h2>7. Pil ve adaptör</h2>
<p>Arızalı ya da bağlı olmayan bir pil de Mac'i yavaşlatıp fanı hızlandırabilir. <strong>Sistem Ayarları › Pil</strong> bölümünden pilin
durumuna bakın ve sağlam olduğunu bildiğiniz başka bir adaptör deneyin.</p>

<h2>Ne zaman durmalı?</h2>
<p>Mac sıvıyla temas ettiyse kapatın ve şarja takmayın: enerji varken korozyon ilerler. Serin bir Mac'te fanın tam devirde dönmesi tek
başına tehlikeli değildir, ama arkasındaki eksik sensör gerçek bir aşırı ısınmayı gizleyebilir.</p>
""",
            "caption": "FixStat'in sıcaklık sensörü kontrolü, iki yapay arızayla gösteriliyor",
        },
    },
    {
        "en": {
            "slug": "kernel-task-high-cpu-mac",
            "title": "kernel_task using a lot of CPU on a Mac: what it means",
            "description": "kernel_task at hundreds of percent and the Mac crawls? Why macOS does this, and how to tell real heat "
                           "from a missing temperature sensor, a battery or an adapter fault.",
            "short": "<p><code>kernel_task</code> is part of macOS, and you cannot quit it. When it takes a lot of CPU, macOS is usually "
                     "<strong>holding the processor back on purpose</strong>. On a hot Mac, cool it down. On a cool Mac, look for a "
                     "missing sensor or a power fault.</p>",
            "body": """
<h2>What kernel_task is doing</h2>
<p>Apple <a href="https://support.apple.com/en-us/102172">explains it this way</a>: one job of <code>kernel_task</code> is to manage the
CPU temperature by making the CPU less available to other processes. It reacts to the problem, it does not cause it. A few percent all
the time is normal.</p>

<h2>1. First, the hot case</h2>
<ul>
<li>In <strong>Activity Monitor › CPU</strong>, look for the process <em>below</em> kernel_task that is using the CPU, and quit it.</li>
<li>Put the Mac on a hard surface, out of the sun, and give it ten minutes.</li>
<li>On Intel MacBook Pros with USB-C on both sides, try charging on the <strong>other side</strong>. Many owners report that charging on
the left, with other devices plugged in there, is enough to trigger it.</li>
<li>If the fan is running, check that air comes out. Dust and dried thermal paste are common on older Macs.</li>
</ul>

<h2>2. Is macOS limiting the CPU?</h2>
<p>On an Intel Mac, run this in Terminal:</p>
<pre><code>pmset -g therm</code></pre>
<p><code>CPU_Speed_Limit = 100</code> means no limit. A lower number means macOS is running the CPU slower. On Apple silicon the command
normally shows only notes that no warning was recorded; that is fine.</p>

<h2>3. The cool case is the interesting one</h2>
<p>If the CPU is cool, nothing heavy is running and the Mac still crawls, heat is not the reason. These are:</p>
<div class="card"><table>
<tr><th>Cause</th><th>Typical signs</th></tr>
<tr><td>A temperature sensor that is missing or broken</td><td>Often after a repair or liquid contact; the fan may run at full speed too</td></tr>
<tr><td>Battery failing, disconnected or not recognised</td><td>Slow on battery or without one, service message in System Settings › Battery</td></tr>
<tr><td>Weak or faulty adapter or cable</td><td>Goes away with another adapter, or on battery</td></tr>
</table></div>

<h2>4. Find the sensor</h2>
<p>A sensor that reads an impossible value is easy to spot: far below zero looks like an open circuit, far above 100 °C on a cool Mac like
a short. A sensor that is stuck at a believable value is harder. It only shows when you load the Mac and that one sensor does not move
with its neighbours.</p>
<p>In FixStat: <strong>Tools › Hardware check › Temperature sensors</strong>, with <strong>Also under CPU and GPU load</strong> turned on. It
lists suspicious sensors by name, and also tells you when the system takes a large share of the CPU while little else is running, or when
an Intel CPU is limited although it is cool.</p>
{figure}
<p>Not every odd value is a fault: some sensors in the list are simply not fitted on a given model. Compare with a good Mac of the same
model, or look yours up in the <a href="{root}models/">list of Mac models</a>.</p>

<h2>5. What not to do</h2>
<p>Old guides suggest deleting or renaming a system file (<code>IOPlatformPluginFamily.kext</code>) so that macOS stops limiting the CPU.
Do not. It removes the protection and leaves the fault in place, and current macOS versions protect that file anyway.</p>

<h2>6. If nothing helps</h2>
<p>On Intel, <a href="https://support.apple.com/en-us/102605">reset the SMC</a>. Start in <strong>safe mode</strong>: if the Mac is fast there,
suspect software such as an old driver or extension. If it is just as slow and cool, it is time for a board-level look at the sensors
and the power circuits.</p>
""",
            "caption": "FixStat's temperature sensor check, shown with two simulated faults",
        },
        "tr": {
            "slug": "kernel-task-yuksek-islemci-kullanimi",
            "title": "Mac'te kernel_task neden bu kadar CPU kullanıyor?",
            "description": "kernel_task yüzde yüzlerce CPU kullanıyor ve Mac çok mu yavaş? macOS bunu neden yapar; gerçek ısınma, "
                           "eksik sıcaklık sensörü, pil ve adaptör arızası nasıl ayrılır?",
            "short": "<p><code>kernel_task</code> macOS'un parçasıdır, kapatamazsınız. Çok CPU kullandığında macOS çoğu zaman "
                     "<strong>işlemciyi bilerek frenliyordur</strong>. Mac sıcaksa soğutun. Mac serinse eksik bir sensör ya da güç "
                     "arızası arayın.</p>",
            "body": """
<h2>kernel_task ne yapıyor?</h2>
<p>Apple <a href="https://support.apple.com/tr-tr/102172">şöyle açıklıyor</a>: <code>kernel_task</code>'ın görevlerinden biri, CPU'yu diğer
işlemlere daha az açarak sıcaklığı yönetmektir. Sorunu çıkaran o değildir, soruna tepki verir. Sürekli yüzde birkaç kullanması normaldir.</p>

<h2>1. Önce sıcak durum</h2>
<ul>
<li><strong>Etkinlik Monitörü › CPU</strong>'da kernel_task'ın <em>altında</em> CPU'yu kullanan işlemi bulup kapatın.</li>
<li>Mac'i sert bir zemine, güneş almayan bir yere koyup on dakika bekleyin.</li>
<li>İki yanında USB-C olan Intel MacBook Pro'larda <strong>diğer taraftan</strong> şarj etmeyi deneyin. Birçok kullanıcı, sol taraftan şarj
ederken orada başka aygıtlar da takılıysa bunun başladığını bildiriyor.</li>
<li>Fan dönüyorsa dışarı hava geldiğine bakın. Eski Mac'lerde toz ve kurumuş termal macun sık görülür.</li>
</ul>

<h2>2. macOS işlemciyi kısıyor mu?</h2>
<p>Intel Mac'te Terminal'e şunu yazın:</p>
<pre><code>pmset -g therm</code></pre>
<p><code>CPU_Speed_Limit = 100</code> sınır yok demektir. Daha düşük bir sayı, macOS'un işlemciyi yavaşlattığını gösterir. Apple Silicon'da
komut normalde yalnızca uyarı kaydı olmadığını yazar, bu bir sorun değildir.</p>

<h2>3. Asıl ilginç olan serin durum</h2>
<p>CPU serin, ağır bir iş çalışmıyor ama Mac yine de çok yavaşsa sebep ısı değildir. Şunlara bakın:</p>
<div class="card"><table>
<tr><th>Sebep</th><th>Tipik belirtiler</th></tr>
<tr><td>Eksik ya da bozuk sıcaklık sensörü</td><td>Çoğunlukla tamir ya da sıvı teması sonrası; fan da tam devirde olabilir</td></tr>
<tr><td>Arızalı, bağlı olmayan ya da tanınmayan pil</td><td>Pildeyken ya da pilsizken yavaş; Sistem Ayarları › Pil'de servis uyarısı</td></tr>
<tr><td>Zayıf ya da arızalı adaptör veya kablo</td><td>Başka adaptörle ya da pildeyken düzelir</td></tr>
</table></div>

<h2>4. Sensörü bulun</h2>
<p>İmkânsız bir değer okuyan sensörü görmek kolaydır: sıfırın çok altı açık devreye, serin bir Mac'te 100 °C'nin çok üstü kısa devreye
benzer. İnandırıcı bir değerde takılı kalan sensör daha zordur. Ancak Mac'i yüklediğinizde, komşuları ısınırken o yerinde kalınca
belli olur.</p>
<p>FixStat'te <strong>Araçlar › Donanım kontrolü › Sıcaklık sensörleri</strong> bölümünü <strong>CPU ve GPU yükü altında da</strong> seçeneği
açıkken çalıştırın. Şüpheli sensörleri adıyla listeler. Başka pek bir şey çalışmazken sistem CPU'nun büyük kısmını alıyorsa ya da Intel
işlemci serin olduğu hâlde kısılıyorsa onu da söyler.</p>
{figure}
<p>Her tuhaf değer arıza değildir: listedeki bazı sensörler o modelde hiç takılı olmayabilir. Aynı modelden sağlam bir Mac'le karşılaştırın
ya da modelinize <a href="{root}models/">Mac modelleri listesinden</a> (İngilizce) bakın.</p>

<h2>5. Yapılmaması gereken</h2>
<p>Eski rehberler, macOS işlemciyi kısmasın diye bir sistem dosyasını (<code>IOPlatformPluginFamily.kext</code>) silmeyi ya da adını
değiştirmeyi önerir. Yapmayın. Korumayı kaldırır, arızayı yerinde bırakır; güncel macOS sürümleri o dosyayı zaten korur.</p>

<h2>6. Hiçbiri işe yaramazsa</h2>
<p>Intel'de <a href="https://support.apple.com/tr-tr/102605">SMC'yi sıfırlayın</a>. Mac'i <strong>güvenli modda</strong> açın: orada hızlıysa
eski bir sürücü ya da eklenti gibi bir yazılımdan şüphelenin. Orada da aynı şekilde yavaş ve serinse, sensörlere ve güç devrelerine kart
seviyesinde bakma zamanı gelmiştir.</p>
""",
            "caption": "FixStat'in sıcaklık sensörü kontrolü, iki yapay arızayla gösteriliyor",
        },
    },
    {
        "en": {
            "slug": "macbook-battery-drains-when-off-or-asleep",
            "title": "MacBook battery drains while shut down or asleep: how to find out why",
            "description": "MacBook loses charge overnight with the lid closed or even when it is off? How to measure the drain in mA "
                           "and tell software wake-ups from a weak battery or a leak on the board.",
            "short": "<p>First find out <strong>when</strong> it drains. Only asleep: usually something keeps waking the Mac, and settings can "
                     "fix it. Also when <strong>fully shut down</strong>: software is out of the picture, and it is the battery or the board.</p>",
            "body": """
<h2>1. Asleep is not off</h2>
<p>Closing the lid puts a MacBook to sleep. To test the other case, choose <strong>Apple menu › Shut Down</strong>. Do each test for a
whole night, on battery, with nothing plugged in: a USB stick, a dongle or a display adapter can draw power on its own.</p>

<h2>2. Measure it</h2>
<p>Write down the percentage before and after. Percentages are coarse, so a short test tells you little. As a rough guide, for a battery of
about 4,400 mAh over 8 hours:</p>
<div class="card"><table>
<tr><th>Mac is…</th><th>Usual</th><th>Raised</th><th>High</th></tr>
<tr><td>Asleep</td><td>under 20 mA (up to 4 %)</td><td>20 – 50 mA (4 – 9 %)</td><td>over 50 mA (more than 9 %)</td></tr>
<tr><td>Shut down</td><td>under 10 mA (up to 2 %)</td><td>10 – 30 mA (2 – 5 %)</td><td>over 30 mA (more than 5 %)</td></tr>
</table></div>
<p class="muted">These are FixStat's rough levels, not Apple's specifications. Models differ.</p>
<p>FixStat reads the charge in mAh from the battery's own gauge before and after, which is much finer than the percentage. Turn on
<strong>Open at login</strong>, let the Mac sleep or shut it down for at least three hours on battery, then open
<strong>Tools › Sleep and wake › Drain detective</strong>.</p>

<h2>3. It only drains asleep</h2>
<p>A sleeping Mac wakes up briefly with the screen off to check mail, the network or notifications. macOS calls these <em>dark wakes</em>. A
few per night are normal, several per hour are not. To see them:</p>
<pre><code>pmset -g log | grep DarkWake | tail -20</code></pre>
<p>The part after <code>due to</code> names what woke the Mac. Then try, one at a time:</p>
<ul>
<li><strong>System Settings › Battery › Options:</strong> set <strong>Wake for network access</strong> to Never or Only on Power Adapter.</li>
<li>On Intel Macs, turn off <strong>Power Nap</strong> on battery.</li>
<li>Turn off Bluetooth for a night, in case a mouse or headset keeps waking the Mac.</li>
<li>If the Mac never falls asleep at all, <code>pmset -g assertions</code> shows which app prevents it.</li>
</ul>
<p>Some guides also turn off <code>tcpkeepalive</code>. That can break Find My while the Mac sleeps, so we would leave it on.</p>
<p>If there are hardly any dark wakes and the drain is still high, a circuit stays powered in sleep that should not. That is a hardware
fault.</p>

<h2>4. It drains while shut down too</h2>
<p>With macOS out of the way, two suspects are left:</p>
<ul>
<li><strong>The battery itself.</strong> A worn cell can discharge on its own. One cell that always ends up lower than the others is a strong
hint. FixStat shows the cell voltages, and the drain detective compares the loss of each cell when the gauge has measured them.</li>
<li><strong>The board.</strong> Some power rails stay on even when the Mac is off. A leaking capacitor or corrosion there drains the battery
quietly.</li>
</ul>
<p>To separate them on the bench: disconnect the battery from the board overnight and compare its voltage before and after. If the pack
loses charge on its own, it is the pack. If it holds, measure the current the board draws while it is off, and look for a warm spot with
a thermal camera.</p>

<h2>5. Do not wait too long</h2>
<p>A battery that stays empty for weeks can be damaged permanently. If you store the Mac, leave it about half full. If the trackpad
has lifted or the case no longer closes flat, the battery is swollen: stop using and charging the Mac, and have the battery replaced.</p>
""",
        },
        "tr": {
            "slug": "macbook-kapaliyken-pil-bitiyor",
            "title": "MacBook kapalıyken veya uykudayken pil bitiyor: sebebi nasıl bulunur?",
            "description": "MacBook kapağı kapalıyken, hatta tamamen kapalıyken gece boyu şarj mı kaybediyor? Tüketimi mA olarak ölçüp "
                           "yazılım uyanmalarını zayıf pilden ve karttaki kaçaktan ayırmanın yolu.",
            "short": "<p>Önce <strong>ne zaman</strong> tükettiğini bulun. Yalnızca uykudaysa çoğu zaman bir şey Mac'i uyandırıyordur ve "
                     "ayarlarla düzelir. <strong>Tamamen kapalıyken</strong> de tüketiyorsa yazılım devre dışıdır: sorun pilde ya da "
                     "karttadır.</p>",
            "body": """
<h2>1. Uyku, kapalı demek değildir</h2>
<p>Kapağı kapatmak MacBook'u uyutur. Diğer durumu denemek için <strong>Apple menüsü › Sistemi Kapat</strong>'ı seçin. Her testi bütün bir
gece, pilde ve hiçbir şey takılı değilken yapın: USB bellek, dongle ya da ekran adaptörü kendi başına güç çekebilir.</p>

<h2>2. Ölçün</h2>
<p>Öncesinde ve sonrasında yüzdeyi not edin. Yüzde kaba bir ölçüdür, kısa bir test pek bir şey söylemez. Yaklaşık 4.400 mAh'lik bir pilde
8 saat için kabaca:</p>
<div class="card"><table>
<tr><th>Mac…</th><th>Olağan</th><th>Yükselmiş</th><th>Yüksek</th></tr>
<tr><td>Uykuda</td><td>20 mA altı (%4'e kadar)</td><td>20 – 50 mA (%4 – 9)</td><td>50 mA üstü (%9'dan fazla)</td></tr>
<tr><td>Kapalı</td><td>10 mA altı (%2'ye kadar)</td><td>10 – 30 mA (%2 – 5)</td><td>30 mA üstü (%5'ten fazla)</td></tr>
</table></div>
<p class="muted">Bunlar FixStat'in kaba seviyeleridir, Apple'ın değerleri değildir. Modeller farklılık gösterir.</p>
<p>FixStat, öncesinde ve sonrasında şarjı pilin kendi ölçüm çipinden (gauge) mAh olarak okur; bu yüzdeden çok daha hassastır.
<strong>Oturum açılışında başlat</strong> seçeneğini açın, Mac'i pilde en az üç saat uyutun ya da kapalı tutun, sonra
<strong>Araçlar › Uyku ve uyanma › Drenaj dedektifi</strong> bölümüne bakın.</p>

<h2>3. Yalnızca uykuda tüketiyorsa</h2>
<p>Uyuyan bir Mac postaya, ağa ya da bildirimlere bakmak için ekranı kapalı hâlde kısa süre uyanır. macOS buna <em>dark wake</em> (karanlık
uyanma) der. Gecede birkaç tanesi normaldir, saatte birkaç tanesi değildir. Görmek için:</p>
<pre><code>pmset -g log | grep DarkWake | tail -20</code></pre>
<p><code>due to</code> yazısından sonrası Mac'i neyin uyandırdığını gösterir. Sonra şunları teker teker deneyin:</p>
<ul>
<li><strong>Sistem Ayarları › Pil › Seçenekler</strong> bölümünde ağ erişimi için uyandırma ayarını kapatın ya da yalnızca güç
adaptöründeyken çalışacak şekilde seçin.</li>
<li>Intel Mac'lerde pildeyken <strong>Power Nap</strong>'i kapatın.</li>
<li>Bir gece Bluetooth'u kapatın; bir fare ya da kulaklık Mac'i uyandırıyor olabilir.</li>
<li>Mac hiç uyumuyorsa <code>pmset -g assertions</code> hangi uygulamanın engellediğini gösterir.</li>
</ul>
<p>Bazı rehberler <code>tcpkeepalive</code> ayarını da kapattırır. Bu, Mac uykudayken Bul özelliğini bozabilir; açık bırakmanızı öneririz.</p>
<p>Karanlık uyanma neredeyse yoksa ve tüketim yine yüksekse, uykuda kapanması gereken bir devre enerjili kalıyordur. Bu bir donanım
arızasıdır.</p>

<h2>4. Kapalıyken de tüketiyorsa</h2>
<p>macOS devrede olmayınca geriye iki şüpheli kalır:</p>
<ul>
<li><strong>Pilin kendisi.</strong> Yıpranmış bir hücre kendi kendine boşalabilir. Hep diğerlerinden düşük kalan tek bir hücre güçlü bir
işarettir. FixStat hücre gerilimlerini gösterir; ölçüm çipi hücreleri ölçtüğünde Drenaj dedektifi her hücrenin kaybını da karşılaştırır.</li>
<li><strong>Kart.</strong> Bazı güç hatları Mac kapalıyken de açık kalır. Orada kaçak yapan bir kondansatör ya da korozyon pili sessizce
boşaltır.</li>
</ul>
<p>Tezgâhta ayırmak için: pili bir gece karttan ayırıp öncesinde ve sonrasında gerilimini karşılaştırın. Paket kendi başına boşalıyorsa
sorun pakettedir. Koruyorsa, kapalıyken kartın çektiği akımı ölçün ve termal kamerayla ısınan noktayı arayın.</p>

<h2>5. Çok beklemeyin</h2>
<p>Haftalarca boş kalan bir pil kalıcı olarak zarar görebilir. Mac'i kaldıracaksanız yarı dolu bırakın. Trackpad kabardıysa ya da kasa
düzgün kapanmıyorsa pil şişmiştir: Mac'i kullanmayı ve şarj etmeyi bırakın, pili değiştirtin.</p>
""",
        },
    },
    {
        "en": {
            "slug": "is-my-macbook-battery-original",
            "title": "Is my MacBook battery original? How to check",
            "description": "How to check whether a MacBook battery is a genuine Apple part: what macOS shows, which gauge values give a "
                           "clone away, and why software alone can never prove it.",
            "short": "<p>No software can <strong>prove</strong> that a MacBook battery is original, because a copy can report any value. But many "
                     "copies get details wrong, and those can be checked in a few minutes. Several mismatches together are a strong sign.</p>",
            "body": """
<h2>1. What macOS tells you</h2>
<p><strong>System Settings › Battery</strong> shows the battery's condition and its maximum capacity on recent versions. That is about health,
not origin: a good copy can show “Normal”.</p>
<p>Since macOS 26, Macs with Apple silicon have a <a href="https://support.apple.com/en-us/123123">Parts &amp; Service</a> section under
<strong>General › About</strong> after a repair. Apple's list of covered parts names the logic board, the Touch ID board and, on some models,
the lid angle sensor or display. At the time of writing, the battery is <strong>not</strong> on it.</p>

<h2>2. Read the battery's own data</h2>
<p>Every MacBook battery has a small chip, the gauge, that reports its values. To see the basic ones in Terminal:</p>
<pre><code>ioreg -rn AppleSmartBattery | grep -oE '"(DeviceName|DesignCapacity|CycleCount)" ?= ?"?[A-Za-z0-9]+"?' | sort -u</code></pre>
<p>Compare <code>DesignCapacity</code> and <code>DeviceName</code> with an original pack of the same model. The
<a href="{root}models/">Mac model pages</a> list the values recorded from genuine packs, where we have them.</p>

<h2>3. Signs of a copy</h2>
<div class="card"><table>
<tr><th>What you see</th><th>Why it matters</th></tr>
<tr><td>Different gauge chip or design capacity than the model's original</td><td>Original packs of one model share these values</td></tr>
<tr><td>Number of cells does not match</td><td>The pack was built differently</td></tr>
<tr><td>Manufacturer data or serial number empty or too short</td><td>Original packs carry both</td></tr>
<tr><td>Cell capacity (Qmax) far above the design capacity</td><td>Made-up data: we have seen 7,150 mAh on a 4,270 mAh pack</td></tr>
<tr><td>Almost no cycles but thousands of operating hours</td><td>The counter was reset, or the record is not real</td></tr>
<tr><td>The pack is older than the Mac model</td><td>A used pack, or a made-up record</td></tr>
</table></div>
<p>A good example: aftermarket packs from four different MacBook Pro models all reported the same life story, 28,160 operating hours at an
average of 27.3 °C. A real gauge keeps counting, so no two packs should match like that.</p>

<h2>4. Let FixStat compare them</h2>
<p><strong>Tools › Battery details › Originality check</strong> goes through these points and gives one of three answers:</p>
<ul>
<li><strong>Consistent with a genuine part:</strong> the values match. This is not proof.</li>
<li><strong>Suspicious:</strong> at least one value does not fit. The list shows which.</li>
<li><strong>Not enough reference data:</strong> we have not recorded enough original packs of this model yet.</li>
</ul>
<p>On macOS 10.15 and older, some of the data is not published for any battery, so missing values there mean nothing.</p>

<h2>5. Not original does not always mean bad</h2>
<p>A decent aftermarket battery can work well, and an original one can be worn out. What counts in daily use:</p>
<ul>
<li>Does it deliver its capacity? A full discharge under a steady load shows it (<strong>Tools › Battery capacity test</strong>).</li>
<li>Do the cells stay close together? A large gap between cells is a bad sign in any pack.</li>
<li>Does the Mac turn off with charge left? Then the pack cannot deliver what it claims.</li>
</ul>
<p>If the battery is swollen, its origin no longer matters: stop using the Mac and have it replaced.</p>

<h2>Buying a used MacBook?</h2>
<p>Ask for the battery details before you pay, and compare the cycle count with the age and look of the Mac. A five-year-old Mac with 3
cycles has had a battery change or a reset. That can be perfectly fine, but the seller should be able to explain it.</p>
""",
        },
        "tr": {
            "slug": "macbook-pili-orijinal-mi",
            "title": "MacBook pili orijinal mi? Nasıl anlaşılır?",
            "description": "MacBook pilinin orijinal Apple parçası olup olmadığı nasıl kontrol edilir: macOS ne gösterir, kopya pili hangi "
                           "değerler ele verir ve yazılım neden tek başına kesin kanıt sayılmaz?",
            "short": "<p>Hiçbir yazılım MacBook pilinin orijinal olduğunu <strong>kanıtlayamaz</strong>, çünkü kopya bir pil istediği değeri "
                     "bildirebilir. Ama birçok kopya ayrıntılarda hata yapar ve bunlar birkaç dakikada kontrol edilir. Birkaç uyumsuzluk "
                     "bir aradaysa bu güçlü bir işarettir.</p>",
            "body": """
<h2>1. macOS ne söyler?</h2>
<p><strong>Sistem Ayarları › Pil</strong> bölümü pilin durumunu, yeni sürümlerde maksimum kapasitesini de gösterir. Bu sağlıkla ilgilidir,
kökenle değil: iyi bir kopya da “Normal” görünebilir.</p>
<p>macOS 26'dan itibaren Apple Silicon Mac'lerde, tamirden sonra <strong>Genel › Hakkında</strong> altında
<a href="https://support.apple.com/tr-tr/123123">Parts &amp; Service</a> (parça ve servis geçmişi) bölümü çıkıyor. Apple'ın listesinde
anakart, Touch ID kartı ve bazı modellerde kapak açısı sensörü ya da ekran var. Bu yazı hazırlanırken pil bu listede
<strong>yoktu</strong>.</p>

<h2>2. Pilin kendi verisini okuyun</h2>
<p>Her MacBook pilinde değerlerini bildiren küçük bir ölçüm çipi (gauge) bulunur. Temel değerleri Terminal'de görmek için:</p>
<pre><code>ioreg -rn AppleSmartBattery | grep -oE '"(DeviceName|DesignCapacity|CycleCount)" ?= ?"?[A-Za-z0-9]+"?' | sort -u</code></pre>
<p><code>DesignCapacity</code> ve <code>DeviceName</code> değerlerini aynı modelin orijinal piliyle karşılaştırın. Orijinal pillerden
kaydettiğimiz değerler, elimizde olan modeller için <a href="{root}models/">Mac modelleri sayfalarında</a> (İngilizce) yazıyor.</p>

<h2>3. Kopya pil işaretleri</h2>
<div class="card"><table>
<tr><th>Gördüğünüz</th><th>Neden önemli</th></tr>
<tr><td>Ölçüm çipi ya da tasarım kapasitesi modelin orijinalinden farklı</td><td>Aynı modelin orijinal pilleri bu değerleri paylaşır</td></tr>
<tr><td>Hücre sayısı uymuyor</td><td>Paket farklı yapılmış</td></tr>
<tr><td>Üretici verisi ya da seri numarası boş veya çok kısa</td><td>Orijinal pillerde ikisi de vardır</td></tr>
<tr><td>Hücre kapasitesi (Qmax) tasarım kapasitesinin çok üstünde</td><td>Uydurma veri: 4.270 mAh'lik bir pakette 7.150 mAh gördük</td></tr>
<tr><td>Döngü sayısı sıfıra yakın ama binlerce çalışma saati var</td><td>Sayaç sıfırlanmış ya da kayıt gerçek değil</td></tr>
<tr><td>Paket, Mac modelinden daha eski</td><td>Kullanılmış bir paket ya da uydurma kayıt</td></tr>
</table></div>
<p>İyi bir örnek: dört farklı MacBook Pro modelinden çıkan yan sanayi pillerin hepsi aynı ömür kaydını bildirdi: 28.160 çalışma saati,
ortalama 27,3 °C. Gerçek bir ölçüm çipi saymaya devam eder, iki paketin böyle birebir aynı olmaması gerekir.</p>

<h2>4. Karşılaştırmayı FixStat yapsın</h2>
<p><strong>Araçlar › Batarya ayrıntıları › Orijinallik kontrolü</strong> bu noktalara tek tek bakar ve üç cevaptan birini verir:</p>
<ul>
<li><strong>Orijinal parçayla uyumlu:</strong> değerler tutuyor. Bu kesin kanıt değildir.</li>
<li><strong>Şüpheli:</strong> en az bir değer uymuyor. Hangisi olduğu listede yazar.</li>
<li><strong>Yeterli referans verisi yok:</strong> bu modelden henüz yeterince orijinal pil kaydetmedik.</li>
</ul>
<p>macOS 10.15 ve öncesinde bu verilerin bir kısmı hiçbir pil için yayınlanmaz; oradaki eksik değerler bir şey göstermez.</p>

<h2>5. Orijinal değilse kötü demek değildir</h2>
<p>Düzgün bir yan sanayi pil iyi çalışabilir, orijinal bir pil de bitmiş olabilir. Günlük kullanımda önemli olanlar:</p>
<ul>
<li>Kapasitesini veriyor mu? Sabit yük altında tam bir deşarj bunu gösterir (<strong>Araçlar › {captest}</strong>).</li>
<li>Hücreler birbirine yakın mı? Hücreler arasında büyük fark her pilde kötü işarettir.</li>
<li>Mac şarj varken kapanıyor mu? O zaman paket gösterdiğini veremiyordur.</li>
</ul>
<p>Pil şiştiyse kökeninin önemi kalmaz: Mac'i kullanmayı bırakın ve pili değiştirtin.</p>

<h2>İkinci el MacBook mu alıyorsunuz?</h2>
<p>Ödemeden önce pil ayrıntılarını isteyin ve döngü sayısını Mac'in yaşı ve görünüşüyle karşılaştırın. Beş yaşında ama 3 döngülü bir
Mac'in ya pili değişmiştir ya da sayacı sıfırlanmıştır. Bunda bir sorun olmayabilir, ama satıcı açıklayabilmelidir.</p>
""",
        },
    },
]


def url_path(lang, slug=""):
    return "guides/" + ("tr/" if lang == "tr" else "") + (slug + ".html" if slug else "")


def shell(lang, title, description, own, paths, body, extra=""):
    """`paths`: site path of this page per language."""
    root = "../../" if lang == "tr" else "../"
    ui = UI[lang]
    other = "en" if lang == "tr" else "tr"
    alternates = "".join(f'<link rel="alternate" hreflang="{k}" href="{SITE}{p}">\n' for k, p in paths.items())
    return f"""<!doctype html>
<html lang="{lang}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{e(title)}</title>
<meta name="description" content="{e(description)}">
<link rel="canonical" href="{SITE}{own}">
{alternates}<link rel="alternate" hreflang="x-default" href="{SITE}{paths['en']}">
<link rel="icon" href="{root}icon.png">
<meta property="og:type" content="article">
<meta property="og:title" content="{e(title)}">
<meta property="og:description" content="{e(description)}">
<meta property="og:url" content="{SITE}{own}">
<meta property="og:image" content="{SITE}icon.png">
{extra}<style>{STYLE}</style>
</head>
<body>
<div class="wrap article">
{body.replace('{root}', root).replace('{switch}', f'<a href="{root}{paths[other]}" hreflang="{other}" lang="{other}">{ui["other"]}</a>')}
</div>
<footer>
  <div class="wrap article">
    <a href="{root}">FixStat</a>
    · <a href="{root}{url_path(lang)}">{ui['guides']}</a>
    · <a href="{root}models/">{ui['models']}</a>
    · <a href="https://github.com/Lapsely/fixstat">GitHub</a>
  </div>
</footer>
</body>
</html>
"""


def cards(lang, skip=None):
    return ('<div class="grid">' + "".join(
        f'<a href="{g[lang]["slug"]}.html"><strong>{e(g[lang]["title"])}</strong></a>' for g in GUIDES if g is not skip) + "</div>")


def main():
    strings = site.load("App/Localizable.xcstrings")["strings"]
    captest = strings["Battery capacity test"]["localizations"]["tr"]["stringUnit"]["value"]
    os.makedirs(os.path.join(OUT, "tr"), exist_ok=True)
    for guide in GUIDES:
        paths = {k: url_path(k, guide[k]["slug"]) for k in ("en", "tr")}
        for lang in ("en", "tr"):
            g, ui = guide[lang], UI[lang]
            text = g["body"].replace("{kernel}", GUIDES[1][lang]["slug"] + ".html").replace("{captest}", captest)
            if "caption" in g:
                text = text.replace("{figure}", figure(lang, g["caption"]))
            body = (f'<header><nav><a href="{{root}}">FixStat</a> › <a href="./">{ui["guides"]}</a> · {{switch}}</nav>\n'
                    f'<h1>{e(g["title"])}</h1>\n<p class="muted">{ui["updated"]}: <time datetime="{UPDATED}">{UPDATED}</time></p></header>\n'
                    f'<div class="short"><p><strong>{ui["short"]}</strong></p>{g["short"]}</div>\n{text}\n'
                    f'<div class="short"><p>{ui["tool"]}</p><p><a href="{DOWNLOAD}">{ui["get"]}</a> · '
                    f'<a href="{ui["installURL"]}">{ui["install"]}</a></p></div>\n<h2>{ui["more"]}</h2>\n{cards(lang, guide)}')
            data = {"@context": "https://schema.org", "@type": "TechArticle", "headline": g["title"],
                    "description": g["description"], "inLanguage": lang, "datePublished": UPDATED, "dateModified": UPDATED,
                    "mainEntityOfPage": SITE + paths[lang], "publisher": {"@type": "Organization", "name": "FixStat", "url": SITE}}
            extra = f'<script type="application/ld+json">{json.dumps(data, ensure_ascii=False)}</script>\n'
            with open(os.path.join(site.ROOT, "docs", paths[lang]), "w", encoding="utf-8") as f:
                f.write(shell(lang, g["title"], g["description"], paths[lang], paths, body, extra))
    index = {k: url_path(k) for k in ("en", "tr")}
    for lang in ("en", "tr"):
        ui = UI[lang]
        body = (f'<header><nav><a href="{{root}}">FixStat</a> › {ui["guides"]} · {{switch}}</nav>\n<h1>{e(ui["indexHead"])}</h1>\n'
                f'<p class="lead">{e(ui["indexLead"])}</p></header>\n{cards(lang)}')
        with open(os.path.join(site.ROOT, "docs", index[lang], "index.html"), "w", encoding="utf-8") as f:
            f.write(shell(lang, ui["indexTitle"], ui["indexLead"], index[lang], index, body))
    site.write_sitemap()
    print(f"wrote {len(GUIDES)} guides in two languages, their indexes and docs/sitemap.xml")


if __name__ == "__main__":
    sys.exit(main())
