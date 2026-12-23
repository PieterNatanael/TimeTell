"""Time Tell 3.46: store pages in ten more languages, matching the app's translations.

  python3 listing_3_46_languages.py                 check lengths, write the review file
  python3 listing_3_46_languages.py --apply         add the ten store pages and read them back
  python3 listing_3_46_languages.py --purchases     add subscription and tip names, read them back

Only the ten new languages are written. The English pages are compared before and after.
"""
import json, os, re, sys, time

APP = "6479016269"
APP_INFO = "574aae59-8129-4083-af23-1afbe6792429"   # editable app info
VERSION = "1878dfb6-2089-42c5-8672-1b8b364d1120"    # version 3.46
PRIVACY = "https://gogoodmood.com/apps/en/timetell/privacy/"
TERMS = "https://gogoodmood.com/apps/en/timetell/terms/"
SUPPORT = TERMS                                      # as on the English pages

GROUP_NAME = "Premium"
YEARLY = "com.timetell.premium.yearly"
TIPS = ["com.timetell.tip.small", "com.timetell.tip.medium", "com.timetell.tip.large"]

L = {}


def page(locale, name, subtitle, keywords, promo, intro, start, heading_inside, bullets,
         heading_included, included, heading_supporter, supporter, lifetime, renews,
         label_privacy, label_terms, whats_new, sub, tips):
    description = "\n\n".join([
        intro, start,
        heading_inside + "\n" + "\n".join("• " + b for b in bullets),
        heading_included + "\n" + included,
        heading_supporter + "\n" + supporter,
        lifetime, renews,
        f"{label_privacy}: {PRIVACY}\n{label_terms}: {TERMS}",
    ])
    L[locale] = dict(name=name, subtitle=subtitle, keywords=keywords, promo=promo, description=description,
                     whatsNew="\n".join("• " + b for b in whats_new), sub=sub, tips=tips)


page("id",
     "Time Tell: Timer Bersuara",
     "Jam bicara untuk fokus & ADHD",
     "pengingat,waktu,lonceng,bel,interval,stopwatch,belajar,olahraga,masak,mindfulness,kerja,konsentrasi",
     "Dengar berapa lama waktu berlalu tanpa melihat ponsel. Suara tenang dan lonceng lembut membantu Anda tetap fokus saat belajar, bekerja, memasak, atau berlatih.",
     "Time Tell mengucapkan berapa lama waktu sudah berlalu, jadi Anda tidak perlu melihat ponsel.",
     "Mulai pewaktu, lalu suara yang tenang memberi tahu Anda tiap 15 detik, 30 detik, atau 1 menit. Berguna saat waktu terasa hilang begitu saja: ketika belajar, bekerja, memasak, berlatih, atau berolahraga, dan bagi siapa pun dengan ADHD atau yang sulit merasakan waktu.",
     "YANG ADA DI DALAMNYA",
     ["TimeTell: mengucapkan waktu yang sudah berlalu. Atur seberapa sering dan seberapa cepat ia berbicara.",
      "Lonceng: bunyi lembut tiap interval dari 5 detik sampai 1 jam, dengan ronde dan mode Kerja & Istirahat.",
      "Catatan: tempat cepat untuk tujuan dan pengingat.",
      "Ketuk jam untuk menjeda, ketuk lagi untuk melanjutkan.",
      "Tetap berjalan di latar belakang dan berbunyi bersama musik Anda.",
      "Sesi berhenti sendiri setelah 2 jam, jadi pewaktu yang terlupa tidak berjalan semalaman. Bisa diubah di Pengaturan.",
      "Dalam bahasa Indonesia: suaranya dan tampilan aplikasinya."],
     "SEMUA SUDAH TERMASUK",
     "Semua pewaktu, lonceng, dan catatan sudah termasuk. Tanpa akun, tanpa iklan.",
     "SUPPORTER (OPSIONAL)",
     "Jadilah Supporter dengan langganan tahunan atau tip sekali bayar, dan bantu Time Tell berkembang. Sebagai tanda terima kasih, Anda mendapat ekstra Supporter.",
     "Jika Anda membeli Time Tell saat masih aplikasi berbayar, Anda sudah menjadi Supporter seumur hidup.",
     "Langganan tahunan diperpanjang otomatis kecuali dibatalkan minimal 24 jam sebelum periode berjalan berakhir. Pembayaran ditagihkan ke Apple ID Anda saat pembelian dikonfirmasi. Anda bisa mengelola atau membatalkannya di Pengaturan > [nama Anda] > Langganan.",
     "Kebijakan Privasi", "Ketentuan Penggunaan",
     ["Time Tell kini berbicara dan tampil dalam bahasa Indonesia.",
      "Gaya layar baru untuk tampilan waktu. Kertas gratis; gaya lainnya ekstra Supporter.",
      "Lonceng: mode baru Kerja & Istirahat untuk olahraga dan sesi fokus.",
      "Sesi kini berhenti sendiri setelah 2 jam. Bisa diubah di Pengaturan.",
      "Layar tetap menyala selama sesi. Bisa dimatikan di Pengaturan.",
      "Perbaikan kecil."],
     ("Supporter Tahunan", "Jaga TimeTell tetap gratis, dapatkan ekstra Supporter"),
     [("Tip Detik", "Terima kasih kecil yang membuka ekstra Supporter"),
      ("Tip Lonceng", "Bunyikan lonceng dan buka ekstra Supporter"),
      ("Tip Menara Jam", "Bangun menara jam dan buka ekstra Supporter")])

page("es-ES",
     "Time Tell: Reloj que habla",
     "Temporizador con voz para TDAH",
     "decir,hora,tiempo,campana,intervalo,concentración,estudio,cocina,ejercicio,cronómetro,mindfulness",
     "Oye cuánto tiempo ha pasado sin mirar el móvil. Una voz serena y una campana suave te ayudan a no perder el hilo al estudiar, trabajar, cocinar o entrenar.",
     "Time Tell dice en voz alta cuánto tiempo ha pasado, para que no tengas que mirar el móvil.",
     "Pon en marcha el temporizador y una voz serena te lo dice cada 15 segundos, 30 segundos o minuto. Ayuda cuando el tiempo se escapa: al estudiar, trabajar, cocinar, practicar o hacer ejercicio, y a quienes tienen TDAH o ceguera temporal y quieren notar cómo pasa el tiempo.",
     "QUÉ INCLUYE",
     ["TimeTell: dice el tiempo transcurrido. Elige cada cuánto habla y a qué velocidad.",
      "Campana: un toque suave en intervalos de 5 segundos a una hora, con rondas y modo Trabajo y descanso.",
      "Notas: un lugar rápido para metas y recordatorios.",
      "Toca el reloj para pausar y vuelve a tocar para seguir.",
      "Sigue funcionando en segundo plano y suena junto a tu música.",
      "Las sesiones se detienen solas tras 2 horas, para que un temporizador olvidado no quede toda la noche. Puedes cambiarlo en Ajustes.",
      "En español: la voz y la app."],
     "TODO INCLUIDO",
     "Todos los temporizadores, campanas y notas están incluidos. Sin cuenta y sin anuncios.",
     "SUPPORTER (OPCIONAL)",
     "Hazte Supporter con una suscripción anual o una propina única y ayuda a que Time Tell crezca. Como agradecimiento, recibes los extras de Supporter.",
     "Si compraste Time Tell cuando era de pago, ya eres Supporter de por vida.",
     "La suscripción anual se renueva automáticamente salvo que la canceles al menos 24 horas antes de que termine el periodo en curso. El pago se carga a tu Apple ID al confirmar la compra. Puedes gestionarla o cancelarla en Ajustes > [tu nombre] > Suscripciones.",
     "Política de privacidad", "Condiciones de uso",
     ["Time Tell ahora habla y se muestra en español.",
      "Nuevos estilos de pantalla. Papel es gratis; los demás son extras de Supporter.",
      "Campana: nuevo modo Trabajo y descanso para entrenar y concentrarte.",
      "Las sesiones ahora se detienen solas tras 2 horas. Puedes cambiarlo en Ajustes.",
      "La pantalla se mantiene encendida durante una sesión. Puedes desactivarlo en Ajustes.",
      "Pequeñas correcciones y mejoras."],
     ("Supporter anual", "Mantén TimeTell gratis y desbloquea los extras"),
     [("Propina Tic", "Un tic de gracias que desbloquea los extras"),
      ("Propina Campana", "Toca la campana y desbloquea los extras"),
      ("Propina Torre del reloj", "Levanta una torre del reloj y desbloquea los extras")])

page("de-DE",
     "Time Tell: Sprechender Timer",
     "Zeitansage für Fokus & ADHS",
     "Uhr,Zeit,ansagen,Gong,Glocke,Intervall,Lernen,Kochen,Training,Stoppuhr,Achtsamkeit,Konzentration",
     "Hör, wie viel Zeit vergangen ist, ohne aufs Handy zu schauen. Eine ruhige Stimme und ein sanfter Gong halten dich beim Lernen, Arbeiten, Kochen oder Trainieren auf Kurs.",
     "Time Tell sagt laut an, wie viel Zeit vergangen ist, damit du nicht aufs Handy schauen musst.",
     "Starte den Timer, und eine ruhige Stimme sagt dir die Zeit alle 15 Sekunden, 30 Sekunden oder jede Minute. Das hilft, wenn die Zeit davonläuft: beim Lernen, Arbeiten, Kochen, Üben oder Trainieren, und allen mit ADHS oder Zeitblindheit, die das Vergehen der Zeit bemerken möchten.",
     "DAS IST DRIN",
     ["TimeTell: sagt die vergangene Zeit an. Du wählst, wie oft und wie schnell.",
      "Gong: ein sanfter Ton in Intervallen von 5 Sekunden bis 1 Stunde, mit Runden und Modus „Arbeit & Pause“.",
      "Notizen: schnell Ziele und Erinnerungen festhalten.",
      "Uhr antippen zum Pausieren, noch einmal tippen zum Fortfahren.",
      "Läuft im Hintergrund weiter und erklingt neben deiner Musik.",
      "Sitzungen enden nach 2 Stunden von selbst, damit kein vergessener Timer die Nacht durchläuft. In den Einstellungen änderbar.",
      "Auf Deutsch: die Stimme und die App."],
     "ALLES INKLUSIVE",
     "Alle Timer, Gongs und Notizen sind enthalten. Kein Konto, keine Werbung.",
     "SUPPORTER (OPTIONAL)",
     "Werde Supporter mit einem Jahresabo oder einem einmaligen Trinkgeld und hilf Time Tell zu wachsen. Als Dank bekommst du die Supporter-Extras.",
     "Wenn du Time Tell gekauft hast, als die App noch kostenpflichtig war, bist du bereits Supporter auf Lebenszeit.",
     "Das Jahresabo verlängert sich automatisch, wenn du nicht mindestens 24 Stunden vor Ende des laufenden Zeitraums kündigst. Die Zahlung wird bei Kaufbestätigung über deine Apple-ID abgerechnet. Verwalten oder kündigen kannst du es unter Einstellungen > [dein Name] > Abonnements.",
     "Datenschutz", "Nutzungsbedingungen",
     ["Time Tell spricht jetzt Deutsch, und die App ist auf Deutsch.",
      "Neue Stile für die Anzeige. Papier ist kostenlos, die anderen sind Supporter-Extras.",
      "Gong: neuer Modus „Arbeit & Pause“ für Training und Fokusphasen.",
      "Sitzungen enden jetzt nach 2 Stunden von selbst. In den Einstellungen änderbar.",
      "Der Bildschirm bleibt während einer Sitzung an. In den Einstellungen abschaltbar.",
      "Kleine Korrekturen und Verbesserungen."],
     ("Jährlicher Supporter", "TimeTell kostenlos halten und Extras freischalten"),
     [("Tick-Trinkgeld", "Ein kleines Danke, das die Extras freischaltet"),
      ("Glocken-Trinkgeld", "Läute die Glocke und schalte die Extras frei"),
      ("Uhrturm-Trinkgeld", "Bau einen Uhrturm und schalte die Extras frei")])

page("fr-FR",
     "Time Tell : minuteur parlant",
     "Horloge vocale TDAH et focus",
     "annonce,heure,temps,carillon,cloche,intervalle,concentration,révision,cuisine,sport,chronomètre",
     "Entendez le temps écoulé sans regarder votre téléphone. Une voix calme et un carillon doux vous aident à garder le cap pour étudier, travailler, cuisiner ou bouger.",
     "Time Tell dit à voix haute combien de temps s’est écoulé, pour ne plus avoir à regarder votre téléphone.",
     "Lancez le minuteur et une voix calme vous l’annonce toutes les 15 secondes, 30 secondes ou chaque minute. Utile quand le temps file : pour étudier, travailler, cuisiner, répéter ou faire du sport, et pour les personnes avec un TDAH ou une cécité temporelle qui veulent sentir le temps passer.",
     "CE QUE CONTIENT L’APP",
     ["TimeTell : annonce le temps écoulé. Choisissez la fréquence et la vitesse.",
      "Carillon : un son doux à intervalles de 5 secondes à 1 heure, avec des tours et un mode Effort et repos.",
      "Notes : un endroit rapide pour les objectifs et les rappels.",
      "Touchez l’horloge pour mettre en pause, touchez à nouveau pour reprendre.",
      "Continue en arrière-plan et se mêle à votre musique.",
      "Les séances s’arrêtent seules après 2 heures, pour qu’un minuteur oublié ne tourne pas toute la nuit. Modifiable dans les réglages.",
      "En français : la voix et l’app."],
     "TOUT EST INCLUS",
     "Tous les minuteurs, carillons et notes sont inclus. Sans compte et sans publicité.",
     "SUPPORTER (FACULTATIF)",
     "Devenez Supporter avec un abonnement annuel ou un pourboire unique et aidez Time Tell à grandir. En remerciement, vous recevez les bonus Supporter.",
     "Si vous avez acheté Time Tell quand l’app était payante, vous êtes déjà Supporter à vie.",
     "L’abonnement annuel se renouvelle automatiquement sauf annulation au moins 24 heures avant la fin de la période en cours. Le paiement est débité sur votre identifiant Apple à la confirmation de l’achat. Gérez-le ou annulez-le dans Réglages > [votre nom] > Abonnements.",
     "Politique de confidentialité", "Conditions d’utilisation",
     ["Time Tell parle désormais français et s’affiche en français.",
      "Nouveaux styles d’affichage. Papier est gratuit ; les autres sont des bonus Supporter.",
      "Carillon : nouveau mode Effort et repos pour le sport et la concentration.",
      "Les séances s’arrêtent désormais seules après 2 heures. Modifiable dans les réglages.",
      "L’écran reste allumé pendant une séance. Vous pouvez le désactiver dans les réglages.",
      "Petites corrections et améliorations."],
     ("Supporter annuel", "Gardez TimeTell gratuit et débloquez les bonus"),
     [("Pourboire Tic", "Un tic de merci qui débloque les bonus Supporter"),
      ("Pourboire Cloche", "Sonnez la cloche et débloquez les bonus Supporter"),
      ("Pourboire Tour de l’horloge", "Élevez une tour d’horloge et débloquez les bonus")])

page("it",
     "Time Tell: Timer parlante",
     "Orologio vocale ADHD e focus",
     "annuncio,ora,tempo,campana,intervallo,concentrazione,studio,cucina,allenamento,cronometro",
     "Senti quanto tempo è passato senza guardare il telefono. Una voce calma e un suono delicato ti aiutano a restare in carreggiata mentre studi, lavori, cucini o ti alleni.",
     "Time Tell dice ad alta voce quanto tempo è passato, così non devi guardare il telefono.",
     "Avvia il timer e una voce calma te lo dice ogni 15 secondi, 30 secondi o ogni minuto. Aiuta quando il tempo sfugge: mentre studi, lavori, cucini, ti eserciti o ti alleni, e a chi ha l’ADHD o la cecità temporale e vuole accorgersi del tempo che passa.",
     "COSA C’È DENTRO",
     ["TimeTell: dice il tempo trascorso. Scegli ogni quanto parla e a che velocità.",
      "Campana: un suono delicato a intervalli da 5 secondi a 1 ora, con round e modalità Lavoro e riposo.",
      "Note: un posto rapido per obiettivi e promemoria.",
      "Tocca l’orologio per la pausa, toccalo di nuovo per continuare.",
      "Continua in background e suona insieme alla tua musica.",
      "Le sessioni si fermano da sole dopo 2 ore, così un timer dimenticato non va avanti tutta la notte. Puoi cambiarlo nelle impostazioni.",
      "In italiano: la voce e l’app."],
     "TUTTO COMPRESO",
     "Tutti i timer, le campane e le note sono compresi. Nessun account, nessuna pubblicità.",
     "SUPPORTER (FACOLTATIVO)",
     "Diventa Supporter con un abbonamento annuale o una mancia una tantum e aiuta Time Tell a crescere. Per ringraziarti, ricevi gli extra Supporter.",
     "Se hai comprato Time Tell quando era a pagamento, sei già Supporter a vita.",
     "L’abbonamento annuale si rinnova automaticamente se non lo disdici almeno 24 ore prima della fine del periodo in corso. Il pagamento viene addebitato sul tuo ID Apple alla conferma dell’acquisto. Puoi gestirlo o annullarlo in Impostazioni > [il tuo nome] > Abbonamenti.",
     "Informativa sulla privacy", "Condizioni d’uso",
     ["Time Tell ora parla italiano ed è in italiano.",
      "Nuovi stili per il display. Carta è gratis; gli altri sono extra Supporter.",
      "Campana: nuova modalità Lavoro e riposo per allenamento e concentrazione.",
      "Ora le sessioni si fermano da sole dopo 2 ore. Puoi cambiarlo nelle impostazioni.",
      "Lo schermo resta acceso durante una sessione. Puoi disattivarlo nelle impostazioni.",
      "Piccole correzioni e miglioramenti."],
     ("Supporter annuale", "Tieni TimeTell gratis e sblocca gli extra"),
     [("Mancia Tic", "Un piccolo grazie che sblocca gli extra Supporter"),
      ("Mancia Campana", "Suona la campana e sblocca gli extra Supporter"),
      ("Mancia Torre dell’orologio", "Alza una torre dell’orologio e sblocca gli extra")])

page("nl-NL",
     "Time Tell: Sprekende timer",
     "Gesproken tijd, focus & ADHD",
     "pratende,klok,omroepen,gong,bel,interval,concentratie,studeren,koken,sporten,stopwatch,mindfulness",
     "Hoor hoeveel tijd er voorbij is zonder op je telefoon te kijken. Een rustige stem en een zachte gong houden je bij de les tijdens studeren, werken, koken of trainen.",
     "Time Tell zegt hardop hoeveel tijd er voorbij is, zodat je niet op je telefoon hoeft te kijken.",
     "Start de timer en een rustige stem vertelt het je elke 15 seconden, 30 seconden of minuut. Handig als de tijd je ontglipt: bij studeren, werken, koken, oefenen of sporten, en voor iedereen met ADHD of tijdblindheid die de tijd wil voelen verstrijken.",
     "WAT ERIN ZIT",
     ["TimeTell: spreekt de verstreken tijd uit. Kies hoe vaak en hoe snel.",
      "Gong: een zacht geluid met intervallen van 5 seconden tot een uur, met rondes en de stand Werk en rust.",
      "Notities: een snelle plek voor doelen en herinneringen.",
      "Tik op de klok om te pauzeren en tik nog eens om door te gaan.",
      "Loopt door op de achtergrond en klinkt naast je muziek.",
      "Sessies stoppen na 2 uur vanzelf, zodat een vergeten timer niet de hele nacht doorloopt. Aan te passen in Instellingen.",
      "In het Nederlands: de stem en de app."],
     "ALLES INBEGREPEN",
     "Alle timers, gongs en notities zijn inbegrepen. Geen account, geen advertenties.",
     "SUPPORTER (OPTIONEEL)",
     "Word Supporter met een jaarabonnement of een eenmalige fooi en help Time Tell groeien. Als dank krijg je de Supporter-extra’s.",
     "Heb je Time Tell gekocht toen het een betaalde app was? Dan ben je al levenslang Supporter.",
     "Het jaarabonnement wordt automatisch verlengd, tenzij je minstens 24 uur voor het einde van de lopende periode opzegt. Betaling loopt bij bevestiging van de aankoop via je Apple ID. Beheren of opzeggen kan via Instellingen > [je naam] > Abonnementen.",
     "Privacybeleid", "Gebruiksvoorwaarden",
     ["Time Tell spreekt nu Nederlands en de app is in het Nederlands.",
      "Nieuwe schermstijlen. Papier is gratis; de andere zijn Supporter-extra’s.",
      "Gong: nieuwe stand Werk en rust voor training en focusblokken.",
      "Sessies stoppen nu na 2 uur vanzelf. Aan te passen in Instellingen.",
      "Het scherm blijft aan tijdens een sessie. Uit te zetten in Instellingen.",
      "Kleine fixes en verbeteringen."],
     ("Jaarlijkse Supporter", "Houd TimeTell gratis en ontgrendel de extra’s"),
     [("Tik-fooi", "Een tikje dank dat de extra’s ontgrendelt"),
      ("Bel-fooi", "Luid de bel en ontgrendel de Supporter-extra’s"),
      ("Klokkentoren-fooi", "Bouw een klokkentoren en ontgrendel de extra’s")])

page("pt-BR",
     "Time Tell: Timer falante",
     "Relógio de voz: TDAH e foco",
     "hora,tempo,avisar,sino,intervalo,concentração,estudo,cozinha,treino,cronômetro,mindfulness",
     "Ouça quanto tempo passou sem olhar o celular. Uma voz calma e um sino suave ajudam você a manter o ritmo para estudar, trabalhar, cozinhar ou treinar.",
     "O Time Tell diz em voz alta quanto tempo passou, para você não precisar olhar o celular.",
     "Inicie o timer e uma voz calma avisa a cada 15 segundos, 30 segundos ou minuto. Ajuda quando o tempo escapa: ao estudar, trabalhar, cozinhar, praticar ou treinar, e para quem tem TDAH ou cegueira temporal e quer perceber o tempo passando.",
     "O QUE TEM DENTRO",
     ["TimeTell: fala o tempo que passou. Escolha a frequência e a velocidade.",
      "Sino: um toque suave em intervalos de 5 segundos a 1 hora, com rodadas e o modo Trabalho e descanso.",
      "Notas: um lugar rápido para metas e lembretes.",
      "Toque no relógio para pausar e toque de novo para continuar.",
      "Continua em segundo plano e toca junto com a sua música.",
      "As sessões param sozinhas após 2 horas, para um timer esquecido não passar a noite ligado. Dá para mudar nos Ajustes.",
      "Em português: a voz e o app."],
     "TUDO INCLUÍDO",
     "Todos os timers, sinos e notas estão incluídos. Sem conta e sem anúncios.",
     "SUPPORTER (OPCIONAL)",
     "Seja um Supporter com uma assinatura anual ou uma gorjeta única e ajude o Time Tell a crescer. Como agradecimento, você recebe os extras de Supporter.",
     "Se você comprou o Time Tell quando ele era pago, você já é Supporter para sempre.",
     "A assinatura anual é renovada automaticamente, a menos que seja cancelada pelo menos 24 horas antes do fim do período atual. A cobrança é feita no seu ID Apple na confirmação da compra. Você pode gerenciar ou cancelar em Ajustes > [seu nome] > Assinaturas.",
     "Política de Privacidade", "Termos de Uso",
     ["O Time Tell agora fala e aparece em português.",
      "Novos estilos de visor. Papel é grátis; os outros são extras de Supporter.",
      "Sino: novo modo Trabalho e descanso para treinos e blocos de foco.",
      "As sessões agora param sozinhas após 2 horas. Dá para mudar nos Ajustes.",
      "A tela fica ligada durante uma sessão. Dá para desativar nos Ajustes.",
      "Pequenas correções e melhorias."],
     ("Supporter anual", "Mantenha o TimeTell grátis e libere os extras"),
     [("Gorjeta Tique", "Um tique de obrigado que libera os extras"),
      ("Gorjeta Sino", "Toque o sino e libere os extras de Supporter"),
      ("Gorjeta Torre do relógio", "Erga uma torre do relógio e libere os extras")])

page("ja",
     "Time Tell: しゃべるタイマー",
     "ADHDと集中のための音声時計",
     "時報,時間,読み上げ,チャイム,ベル,インターバル,勉強,料理,筋トレ,ストップウォッチ,時間管理,マインドフルネス,作業",
     "スマホを見なくても、経った時間が耳でわかります。落ち着いた声とやさしいチャイムが、勉強、仕事、料理、トレーニングのペースを支えます。",
     "Time Tellは経過時間を声で読み上げます。スマホを見る必要はありません。",
     "タイマーを開始すると、落ち着いた声が15秒、30秒、1分ごとに時間を知らせます。勉強、仕事、料理、練習、運動の最中に時間を忘れがちな方や、ADHDや時間感覚の弱さがあり、時間の経過に気づきたい方に役立ちます。",
     "できること",
     ["TimeTell：経過時間を読み上げます。間隔と話す速さを選べます。",
      "チャイム：5秒から1時間の間隔でやさしく鳴ります。ラウンドや「作業と休憩」モードも。",
      "メモ：目標やリマインダーをすぐに書き留められます。",
      "時計をタップで一時停止、もう一度タップで再開。",
      "バックグラウンドでも動き続け、音楽と一緒に鳴ります。",
      "セッションは2時間で自動的に止まるので、止め忘れても一晩中鳴りません。設定で変更できます。",
      "声もアプリの表示も日本語です。"],
     "すべて使えます",
     "タイマー、チャイム、メモはすべて使えます。アカウント登録も広告もありません。",
     "SUPPORTER（任意）",
     "年間サブスクリプションか一回限りのチップでSupporterになり、Time Tellの成長を応援できます。お礼としてSupporter特典を使えます。",
     "Time Tellが有料アプリだった頃に購入された方は、すでに永久のSupporterです。",
     "年間サブスクリプションは、現在の期間が終了する24時間前までに解約しない限り自動更新されます。料金は購入確定時にApple IDに請求されます。管理や解約は「設定」>［自分の名前］>「サブスクリプション」でできます。",
     "プライバシーポリシー", "利用規約",
     ["Time Tellが日本語で話し、表示も日本語になりました。",
      "画面の表示スタイルを追加しました。ペーパーは無料、そのほかはSupporter特典です。",
      "チャイム：運動や集中に使える「作業と休憩」モードを追加。",
      "セッションは2時間で自動的に止まるようになりました。設定で変更できます。",
      "セッション中は画面がオンのままになります。設定でオフにできます。",
      "細かな修正と改善。"],
     ("年間Supporter", "TimeTellを無料に保ち、Supporter特典を解除"),
     [("チクタクのチップ", "小さなありがとうで、Supporter特典を解除"),
      ("ベルのチップ", "ベルを鳴らして、Supporter特典を解除"),
      ("時計台のチップ", "時計台を建てて、Supporter特典を解除")])

page("ko",
     "Time Tell: 말하는 타이머",
     "ADHD와 집중을 위한 음성 시계",
     "시간,알림,읽어주기,차임,종,인터벌,간격,공부,요리,운동,스톱워치,시간관리,마음챙김,집중력",
     "휴대폰을 보지 않아도 지난 시간을 들을 수 있어요. 차분한 음성과 부드러운 차임이 공부, 업무, 요리, 운동의 흐름을 지켜 줍니다.",
     "Time Tell은 지난 시간을 소리 내어 알려 주므로 휴대폰을 볼 필요가 없습니다.",
     "타이머를 시작하면 차분한 음성이 15초, 30초 또는 1분마다 시간을 알려 줍니다. 공부, 업무, 요리, 연습, 운동 중에 시간 가는 줄 모를 때, 그리고 ADHD나 시간 감각의 어려움이 있어 시간의 흐름을 느끼고 싶은 분에게 도움이 됩니다.",
     "주요 기능",
     ["TimeTell: 지난 시간을 읽어 줍니다. 간격과 말하는 속도를 고를 수 있습니다.",
      "차임: 5초에서 1시간 간격으로 부드럽게 울리며, 라운드와 ‘집중과 휴식’ 모드가 있습니다.",
      "메모: 목표와 할 일을 빠르게 적어 둡니다.",
      "시계를 탭하면 일시 정지, 다시 탭하면 계속됩니다.",
      "백그라운드에서도 계속 작동하며 음악과 함께 들립니다.",
      "세션은 2시간 후 스스로 멈추므로, 잊은 타이머가 밤새 돌지 않습니다. 설정에서 바꿀 수 있습니다.",
      "음성과 앱 화면 모두 한국어입니다."],
     "모두 포함",
     "모든 타이머, 차임, 메모가 포함되어 있습니다. 계정도 광고도 없습니다.",
     "SUPPORTER (선택)",
     "연간 구독이나 한 번의 팁으로 Supporter가 되어 Time Tell의 성장을 도와주세요. 감사의 뜻으로 Supporter 혜택을 드립니다.",
     "Time Tell이 유료 앱이던 때에 구입하셨다면 이미 평생 Supporter입니다.",
     "연간 구독은 현재 기간이 끝나기 24시간 전까지 해지하지 않으면 자동으로 갱신됩니다. 요금은 구입 확인 시 Apple ID로 청구됩니다. 설정 > [사용자 이름] > 구독에서 관리하거나 해지할 수 있습니다.",
     "개인정보 처리방침", "이용 약관",
     ["이제 Time Tell이 한국어로 말하고, 화면도 한국어로 표시됩니다.",
      "새로운 화면 스타일이 추가되었습니다. 종이는 무료이며, 나머지는 Supporter 전용입니다.",
      "차임: 운동과 집중 시간을 위한 ‘집중과 휴식’ 모드 추가.",
      "이제 세션은 2시간 후 스스로 멈춥니다. 설정에서 바꿀 수 있습니다.",
      "세션 중에는 화면이 켜져 있습니다. 설정에서 끌 수 있습니다.",
      "작은 수정과 개선."],
     ("연간 Supporter", "TimeTell을 무료로 지키고 Supporter 혜택 받기"),
     [("째깍 팁", "작은 감사의 팁으로 Supporter 혜택 잠금 해제"),
      ("종 팁", "종을 울리고 Supporter 혜택 잠금 해제"),
      ("시계탑 팁", "시계탑을 세우고 Supporter 혜택 잠금 해제")])

page("zh-Hans",
     "Time Tell: 语音报时计时器",
     "专注与 ADHD 的语音时钟",
     "说话,时间,播报,钟声,铃声,间隔,学习,做饭,健身,秒表,时间管理,正念,番茄,提醒,定时",
     "不用看手机，也能听到已经过去了多久。平和的语音和轻柔的钟声，陪你在学习、工作、做饭和锻炼时把握节奏。",
     "Time Tell 会把已经过去的时间读出来，让你不必一直看手机。",
     "启动计时器后，平和的语音每隔15秒、30秒或1分钟告诉你时间。当时间在不知不觉中溜走时很有帮助：学习、工作、做饭、练习或锻炼时，以及有 ADHD 或时间盲、希望察觉时间流逝的人。",
     "功能一览",
     ["TimeTell：读出已经过去的时间。播报间隔和语速可选。",
      "钟声：按5秒到1小时的间隔轻声响起，支持回合和“工作与休息”模式。",
      "备忘：快速记下目标和提醒。",
      "轻点时钟暂停，再点继续。",
      "在后台持续运行，可与音乐一起播放。",
      "计时2小时后自动停止，忘记关闭也不会响一整夜。可在“设置”中更改。",
      "语音和界面都是中文。"],
     "全部包含",
     "所有计时、钟声和备忘功能均已包含。无需账号，没有广告。",
     "SUPPORTER（可选）",
     "通过年度订阅或一次性打赏成为 Supporter，帮助 Time Tell 成长。作为答谢，你将获得 Supporter 专享内容。",
     "如果你在 Time Tell 还是付费应用时购买过，你已是终身 Supporter。",
     "除非在当期结束前至少24小时取消，否则年度订阅会自动续订。确认购买时从你的 Apple ID 扣款。可在“设置 > [你的姓名] > 订阅”中管理或取消。",
     "隐私政策", "使用条款",
     ["Time Tell 现在会说中文，界面也是中文。",
      "新增屏显样式。“纸张”免费，其他为 Supporter 专享。",
      "钟声：新增适合锻炼和专注的“工作与休息”模式。",
      "计时现在会在2小时后自动停止。可在“设置”中更改。",
      "计时期间屏幕保持常亮。可在“设置”中关闭。",
      "小修复与改进。"],
     ("年度 Supporter", "让 TimeTell 保持免费，解锁专享内容"),
     [("滴答打赏", "一声滴答的谢意，解锁 Supporter 专享内容"),
      ("铃声打赏", "敲响铃声，解锁 Supporter 专享内容"),
      ("钟楼打赏", "建一座钟楼，解锁 Supporter 专享内容")])

# "番茄" refers to a trademarked technique in several markets; leave it out.
L["zh-Hans"]["keywords"] = L["zh-Hans"]["keywords"].replace("番茄,", "")

FIELDS = (("name", 30), ("subtitle", 30), ("keywords", 100), ("promo", 170), ("description", 4000), ("whatsNew", 4000))


def check():
    problems = []
    for loc, t in L.items():
        problems += [f"{loc} {f}: {len(t[f])} > {cap}" for f, cap in FIELDS if len(t[f]) > cap]
        taken = set(re.split(r"[\s:&,：]+", (t["name"] + " " + t["subtitle"]).lower()))
        dup = set(t["keywords"].lower().split(",")) & taken
        if dup:
            problems.append(f"{loc} keywords repeat {dup}")
        for name, desc in [t["sub"], *t["tips"]]:
            if len(name) > 30: problems.append(f"{loc} purchase name {len(name)} > 30: {name}")
            if len(desc) > 55: problems.append(f"{loc} purchase text {len(desc)} > 55: {desc}")
    print(f"{len(L)} languages; problems:", "\n".join(problems) or "none")
    return not problems


def review_file():
    out = ["# Time Tell 3.46: ten new store languages", ""]
    for loc, t in L.items():
        out += [f"## {loc}", f"**Name:** {t['name']}", "", f"**Subtitle:** {t['subtitle']}", "",
                f"**Keywords:** {t['keywords']}", "", f"**Promotional text:** {t['promo']}", "",
                "**Description:**", "", t["description"], "", "**What's New:**", "", t["whatsNew"], "",
                f"**Yearly subscription:** {t['sub'][0]} — {t['sub'][1]}", ""]
        out += [f"**Tip:** {n} — {d}" for n, d in t["tips"]] + [""]
    path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "listing-3.46-languages-review.md")
    open(path, "w", encoding="utf-8").write("\n".join(out))


# ---------- App Store Connect ----------

def client():
    sys.path.insert(0, os.path.expanduser("~/.appstoreconnect/tools"))
    import asc

    def get(path):
        for _ in range(8):
            try:
                return asc.get(path)
            except OSError:
                time.sleep(8)
        raise SystemExit("network: " + path)

    def by_locale(path):
        return {x["attributes"]["locale"]: {**x["attributes"], "id": x["id"]} for x in get(path)["data"]}

    def upsert(kind, list_path, locale, attributes, rel_name, rel_type, rel_id):
        """Create the localization, or change it if it is already there. Safe to repeat after a dropped connection."""
        for attempt in range(8):
            have = by_locale(list_path).get(locale)
            try:
                if have is None:
                    asc.call("POST", f"/v1/{kind}", {"data": {"type": kind, "attributes": {"locale": locale, **attributes},
                             "relationships": {rel_name: {"data": {"type": rel_type, "id": rel_id}}}}})
                elif any(have.get(k) != v for k, v in attributes.items()):
                    asc.call("PATCH", f"/v1/{kind}/{have['id']}", {"data": {"type": kind, "id": have["id"], "attributes": attributes}})
                return
            except OSError:
                time.sleep(8)
        raise SystemExit(f"network: {kind} {locale}")

    return get, by_locale, upsert


INFO_LIST = f"/v1/appInfos/{APP_INFO}/appInfoLocalizations?limit=50"
VERSION_LIST = f"/v1/appStoreVersions/{VERSION}/appStoreVersionLocalizations?limit=50"
INFO_KEYS = ("name", "subtitle", "privacyPolicyUrl")
VERSION_KEYS = ("keywords", "promotionalText", "description", "whatsNew", "supportUrl", "marketingUrl")


def wanted(t):
    return ({"name": t["name"], "subtitle": t["subtitle"], "privacyPolicyUrl": PRIVACY},
            {"keywords": t["keywords"], "promotionalText": t["promo"], "description": t["description"],
             "whatsNew": t["whatsNew"], "supportUrl": SUPPORT})


def apply():
    get, by_locale, upsert = client()
    state = get(f"/v1/appStoreVersions/{VERSION}")["data"]["attributes"]["appStoreState"]
    if state not in ("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED"):
        raise SystemExit(f"3.46 is {state}, not editable")

    def others():
        i, v = by_locale(INFO_LIST), by_locale(VERSION_LIST)
        return {loc: [i.get(loc, {}).get(k) for k in INFO_KEYS] + [v.get(loc, {}).get(k) for k in VERSION_KEYS]
                for loc in set(i) | set(v) if loc not in L}

    before = others()
    for loc, t in L.items():
        info, version = wanted(t)
        upsert("appInfoLocalizations", INFO_LIST, loc, info, "appInfo", "appInfos", APP_INFO)
        upsert("appStoreVersionLocalizations", VERSION_LIST, loc, version, "appStoreVersion", "appStoreVersions", VERSION)
        print(loc, "written", flush=True)
    infos, versions = by_locale(INFO_LIST), by_locale(VERSION_LIST)
    bad = [f"{loc} {k}" for loc, t in L.items() for want, got in zip(wanted(t), (infos.get(loc, {}), versions.get(loc, {})))
           for k, v in want.items() if got.get(k) != v]
    print("read back:", "all match" if not bad else bad)
    print("languages on 3.46:", len(versions), "| English pages:", "unchanged" if others() == before else "CHANGED")


def purchases():
    get, by_locale, upsert = client()
    groups = get(f"/v1/apps/{APP}/subscriptionGroups")["data"]
    if len(groups) != 1:
        raise SystemExit(f"expected one subscription group, found {len(groups)}")
    group = groups[0]["id"]
    yearly = [s["id"] for s in get(f"/v1/subscriptionGroups/{group}/subscriptions")["data"] if s["attributes"]["productId"] == YEARLY][0]
    iaps = {p["attributes"]["productId"]: p["id"] for p in get(f"/v1/apps/{APP}/inAppPurchasesV2?limit=50")["data"]}
    targets = [("subscription group", "subscriptionGroupLocalizations", f"/v1/subscriptionGroups/{group}/subscriptionGroupLocalizations?limit=50",
                "subscriptionGroup", "subscriptionGroups", group, lambda t: {"name": GROUP_NAME}),
               ("yearly", "subscriptionLocalizations", f"/v1/subscriptions/{yearly}/subscriptionLocalizations?limit=50",
                "subscription", "subscriptions", yearly, lambda t: {"name": t["sub"][0], "description": t["sub"][1]})]
    for n, pid in enumerate(TIPS):
        targets.append((pid, "inAppPurchaseLocalizations", f"/v2/inAppPurchases/{iaps[pid]}/inAppPurchaseLocalizations?limit=50",
                        "inAppPurchaseV2", "inAppPurchases", iaps[pid],
                        lambda t, n=n: {"name": t["tips"][n][0], "description": t["tips"][n][1]}))
    for label, kind, path, rel, rel_type, rel_id, text in targets:
        english = lambda: {k: (v.get("name"), v.get("description")) for k, v in by_locale(path).items() if k not in L}
        before = english()
        for loc, t in L.items():
            upsert(kind, path, loc, text(t), rel, rel_type, rel_id)
        have = by_locale(path)
        bad = [loc for loc, t in L.items() if any(have.get(loc, {}).get(k) != v for k, v in text(t).items())]
        print(f"{label}: {len(have)} languages,", "all match" if not bad else f"wrong: {bad}",
              "| English", "unchanged" if english() == before else "CHANGED", flush=True)


if __name__ == "__main__":
    ok = check()
    review_file()
    if not ok:
        sys.exit(1)
    if "--apply" in sys.argv:
        apply()
    if "--purchases" in sys.argv:
        purchases()
