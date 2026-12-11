#!/usr/bin/env python3
"""Gera as páginas do site do Smashot (pasta site/) em português, espanhol e inglês.

Uso: python3 scripts/build_site.py
Edite os textos em LANGS e rode de novo. A Cloudflare publica a pasta site/
quando a branch main recebe o commit.
"""
import html
import json
import os
import pathlib

BASE = "https://smashot.pages.dev"
CONTACT = "rodrigo.andreaza@gmail.com"
ROOT = pathlib.Path(__file__).resolve().parent.parent / "site"
# Fotos reais tiradas pelo Smashot (limpas). O mapeamento do corpo vem de scripts/shots-overlay.json e aparece por cima nos 2 primeiros segundos de cada foto.
# (arquivo, tipo do golpe). A primeira é a que carrega primeiro e vai para a imagem de compartilhamento.
SHOTS = [("shot-9203.jpg", "bh"), ("shot-9182.jpg", "fh"), ("shot-9188.jpg", "sv"), ("shot-9176.jpg", "fh"),
         ("shot-9199.jpg", "bh"), ("shot-9178.jpg", "fh"), ("shot-9185.jpg", "sv")]

LANGS = {
"pt": dict(
    code="pt-BR", og_locale="pt_BR", path="/", privacy="/privacidade", og="/og.png",
    label="Português", short="PT",
    title="Smashot: fotógrafo automático de tênis, padel e beach tennis para iPhone",
    desc="Apoie o iPhone e vá jogar. O Smashot reconhece seus golpes e faz fotos e vídeos sozinho no tênis, beach tennis, padel, pickleball e ping-pong. Grátis para começar, pagamento único para liberar tudo.",
    og_title="Smashot: você joga, ele fotografa",
    og_desc="Apoie o iPhone e jogue. O Smashot fotografa e filma seus melhores golpes sozinho. Grátis para começar, sem mensalidade.",
    nav_how="Como funciona", nav_price="Preço", nav_faq="Dúvidas", nav_cta="Quero testar",
    eyebrow="Fotógrafo automático para iPhone",
    h1="Você joga.<br><em>O Smashot fotografa.</em>",
    lead="Apoie o iPhone, comece a sessão e vá jogar. O app reconhece o seu movimento e faz fotos e vídeos no momento certo, sem ninguém segurando o celular.",
    cta="Quero testar antes", soon="Em breve na",
    note="Tênis, beach tennis, padel, pickleball, ping-pong e mais",
    price_line="Grátis para começar · <b>R$ 49,90</b> uma vez só para liberar tudo · Sem mensalidade",
    trust=["Funciona sem internet", "Sem conta", "Sem anúncios", "Fotos só no seu iPhone"],
    hud_live="AO VIVO", hud_hit={"fh": "Golpe detectado · forehand", "bh": "Golpe detectado · backhand", "sv": "Golpe detectado · saque"},
    hud_count=("{n} foto", "{n} fotos"), hud_real="Foto real do app",
    hud_map="Mapeando o corpo",
    frame_alt={"fh": "Foto real tirada pelo Smashot: forehand no fundo da quadra.",
               "bh": "Foto real tirada pelo Smashot: backhand no fundo da quadra.",
               "sv": "Foto real tirada pelo Smashot: saque."},
    car_label="Fotos reais tiradas pelo Smashot", car_dot="Ver foto {n}",
    steps_h="Três passos. Nenhum fotógrafo.",
    steps_p="Sem tripé com timer, sem pedir para o amigo, sem gravar o treino inteiro para tirar print depois.",
    steps=[("Apoie o iPhone", "No suporte, no alambrado, no banco ou ao lado da mesa, de onde dê para ver você jogando. Na vertical ou na horizontal."),
           ("Jogue", "Toque no botão e vá jogar. O Smashot acompanha seus movimentos e escolhe os melhores momentos."),
           ("Poste", "No fim, as melhores fotos e vídeos estão separados, prontos para o recorte do Instagram.")],
    sports_h="Seu esporte, seu fotógrafo",
    sports_p="Onde tiver movimento, tem foto. O Smashot acompanha o corpo e a aceleração do braço e clica no auge do lance. Nasceu nos esportes de raquete e vai além deles.",
    sports=[("Tênis", "Saque, forehand, backhand e voleio"), ("Beach tennis", "Smash, saque e defesa na areia"),
            ("Padel", "Bandeja, víbora e jogo de rede"), ("Pickleball", "Saque, dink e ataque na cozinha"),
            ("Ping-pong", "Top spin e ataque na mesa"), ("Badminton e squash", "Smash, drop e jogo de parede"),
            ("Vôlei e vôlei de praia", "Ataque, saque e bloqueio"), ("Treino funcional e crossfit", "Saltos, arremessos e explosão")],
    feat_h="Um olho de fotógrafo dentro do seu iPhone",
    feat_p="O Smashot usa regras de fotografia de verdade para decidir quando clicar.",
    feats=[("Foto no instante do golpe", "Ele percebe a aceleração do movimento e dispara uma rajada antes do impacto, em 12 MP e com obturador rápido."),
           ("Vídeo da jogada inteira", "Clipes de 3 a 6 segundos com a preparação, o lance e a finalização. Dá para ver em câmera lenta."),
           ("Só as melhores ficam", "Fotos tremidas e repetidas são descartadas durante a sessão. Você escolhe entre as boas."),
           ("Recorte pronto para postar", "Moldura 4:5 que você ajusta com o dedo e salva na resolução total."),
           ("Composição de profissional", "Terços, espaço na direção do golpe, corpo inteiro no quadro e rosto bem iluminado entram na nota de cada foto."),
           ("Tudo no seu aparelho", "Nada é enviado para servidores. As fotos só saem do app quando você salva ou compartilha.")],
    price_h="Um preço, uma vez só",
    price_p="Comece grátis. Se gostar, libere o Smashot Completo com um único pagamento. Sem assinatura e sem renovação.",
    free_name="Grátis", free_price="R$ 0", free_sub="para sempre",
    free_items=["Até 5 fotos por sessão (ou 5 clipes no modo só vídeo)", "Todos os esportes e recursos de captura", "Fotos e vídeos guardados no seu iPhone"],
    pro_name="Smashot Completo", pro_price="R$ 49,90", pro_sub="pagamento único", pro_tag="Sem mensalidade",
    pro_items=["Fotos e vídeos sem limite em todas as sessões", "Sem assinatura e sem renovação", "Vale nos seus aparelhos com o mesmo ID Apple", "Restaure a compra quando trocar de iPhone"],
    price_fine="Preço na App Store do Brasil, com impostos. A compra é feita pela Apple, e o valor aparece na tela de confirmação antes de você pagar. Disponível quando o app chegar à App Store.",
    price_amount="49.90", price_currency="BRL",
    privacy_h="Sua quadra, suas fotos",
    privacy_p="O Smashot não tem conta, não tem anúncio e não envia suas imagens para lugar nenhum. A análise acontece no iPhone e tudo fica com você.",
    privacy_link="Leia a política de privacidade",
    quote="Criado por quem passou <span>22 anos atrás das câmeras de TV</span> e joga tênis há 30.",
    author="Rodrigo Andreaza, criador do Smashot",
    creator_p="O Smashot nasceu da experiência de quem fez cobertura esportiva ao vivo e sabe o que torna uma imagem de esporte boa: o momento do golpe, o enquadramento e a luz.",
    stat1="anos de quadra", stat2="anos de TV",
    faq_h="Dúvidas frequentes",
    faq=[("Preciso de tripé?", "Não. Basta um apoio firme de onde a câmera veja você jogando: um suporte, o alambrado, o banco ou a beira da mesa. Funciona na vertical e na horizontal."),
         ("Funciona sem internet?", "Sim. Toda a análise acontece no iPhone, então o Smashot funciona na quadra mesmo sem sinal."),
         ("Quais iPhones são compatíveis?", "iPhones com iOS 17 ou mais recente."),
         ("É assinatura?", "Não. O Smashot Completo é um pagamento único. Você paga uma vez e usa sem limite, sem mensalidade."),
         ("Posso usar em mais de um aparelho?", "Sim, nos aparelhos com o mesmo ID Apple. Num iPhone novo, toque em Restaurar compras nos Ajustes do app."),
         ("Serve para outros esportes?", "Sim. Ele nasceu no tênis e acompanha o corpo e o movimento do braço, então funciona no beach tennis, padel, pickleball, ping-pong e em outros esportes com golpes rápidos."),
         ("Minhas fotos vão para algum servidor?", "Não. O Smashot não tem conta nem servidor. Fotos e vídeos ficam no app até você salvar na galeria ou compartilhar."),
         ("Quando chega à App Store?", "O Smashot está em testes finais. Mande um e-mail para entrar no beta e saber do lançamento em primeira mão.")],
    final_h="Seja dos primeiros a testar",
    final_p="O Smashot está em fase de testes. Mande um e-mail e receba o convite do beta no seu iPhone.",
    final_btn="Quero o convite do beta", final_small="Grátis para começar. Sem mensalidade.",
    mail_subject="Quero testar o Smashot",
    footer="© 2026 Smashot · Feito em Porto Alegre", privacy_word="Política de privacidade", contact="Contato",
    banner="Esta página também está em português", banner_go="Ver em português",
    icon_alt="Ícone do Smashot", lang_nav="Idioma",
    os="iOS 17 ou mais recente",
),
"es": dict(
    code="es-ES", og_locale="es_ES", path="/es/", privacy="/es/privacidad", og="/og-es.png",
    label="Español", short="ES",
    title="Smashot: fotógrafo automático de tenis y pádel para iPhone",
    desc="Apoya el iPhone y a jugar. Smashot reconoce tus golpes y hace fotos y vídeos solo en tenis, pádel, pickleball, beach tennis y tenis de mesa. Gratis para empezar, pago único para desbloquearlo todo.",
    og_title="Smashot: tú juegas, él hace las fotos",
    og_desc="Apoya el iPhone y juega. Smashot fotografía y graba tus mejores golpes solo. Gratis para empezar, sin suscripción.",
    nav_how="Cómo funciona", nav_price="Precio", nav_faq="Preguntas", nav_cta="Quiero probarlo",
    eyebrow="Fotógrafo automático para iPhone",
    h1="Tú juegas.<br><em>Smashot hace las fotos.</em>",
    lead="Apoya el iPhone, empieza la sesión y a jugar. La app reconoce tu movimiento y hace fotos y vídeos en el momento justo, sin nadie sujetando el móvil.",
    cta="Quiero probarlo antes", soon="Próximamente en",
    note="Tenis, pádel, beach tennis, pickleball, tenis de mesa y más",
    price_line="Gratis para empezar · <b>19,99 €</b> una sola vez para desbloquearlo todo · Sin suscripción",
    trust=["Funciona sin conexión", "Sin cuenta", "Sin anuncios", "Las fotos, solo en tu iPhone"],
    hud_live="EN VIVO", hud_hit={"fh": "Golpe detectado · drive", "bh": "Golpe detectado · revés", "sv": "Golpe detectado · saque"},
    hud_count=("{n} foto", "{n} fotos"), hud_real="Foto real de la app",
    hud_map="Mapeando el cuerpo",
    frame_alt={"fh": "Foto real hecha con Smashot: drive desde el fondo de la pista.",
               "bh": "Foto real hecha con Smashot: revés desde el fondo de la pista.",
               "sv": "Foto real hecha con Smashot: saque."},
    car_label="Fotos reales hechas con Smashot", car_dot="Ver foto {n}",
    steps_h="Tres pasos. Ningún fotógrafo.",
    steps_p="Sin trípode con temporizador, sin pedírselo a un amigo, sin grabar todo el entrenamiento para hacer capturas después.",
    steps=[("Apoya el iPhone", "En un soporte, en la valla, en el banco o junto a la mesa, desde donde se te vea jugar. En vertical o en horizontal."),
           ("Juega", "Toca el botón y a jugar. Smashot sigue tus movimientos y elige los mejores momentos."),
           ("Publica", "Al terminar, las mejores fotos y vídeos están separados y listos para el recorte de Instagram.")],
    sports_h="Tu deporte, tu fotógrafo",
    sports_p="Donde hay movimiento, hay foto. Smashot sigue el cuerpo y la aceleración del brazo y dispara en el punto álgido de la jugada. Nació en los deportes de raqueta y va más allá.",
    sports=[("Tenis", "Saque, drive, revés y volea"), ("Pádel", "Bandeja, víbora y juego en la red"),
            ("Beach tennis", "Smash, saque y defensa en la arena"), ("Pickleball", "Saque, dink y ataque en la cocina"),
            ("Tenis de mesa", "Topspin y ataque en la mesa"), ("Bádminton y squash", "Smash, dejada y juego de pared"),
            ("Vóley y vóley playa", "Remate, saque y bloqueo"), ("Entrenamiento funcional", "Saltos, lanzamientos y explosividad")],
    feat_h="Un ojo de fotógrafo dentro de tu iPhone",
    feat_p="Smashot usa reglas de fotografía de verdad para decidir cuándo disparar.",
    feats=[("Foto en el instante del golpe", "Detecta la aceleración del movimiento y dispara una ráfaga antes del impacto, a 12 MP y con obturación rápida."),
           ("Vídeo de la jugada entera", "Clips de 3 a 6 segundos con la preparación, el golpe y el final. Puedes verlos a cámara lenta."),
           ("Solo se quedan las mejores", "Las fotos movidas y repetidas se descartan durante la sesión. Tú eliges entre las buenas."),
           ("Recorte listo para publicar", "Marco 4:5 que ajustas con el dedo y guardas a resolución completa."),
           ("Composición de profesional", "Tercios, espacio en la dirección del golpe, cuerpo entero en el encuadre y cara bien iluminada cuentan en la nota de cada foto."),
           ("Todo en tu dispositivo", "Nada se envía a servidores. Las fotos solo salen de la app cuando las guardas o las compartes.")],
    price_h="Un precio, una sola vez",
    price_p="Empieza gratis. Si te gusta, desbloquea Smashot Completo con un único pago. Sin suscripción y sin renovaciones.",
    free_name="Gratis", free_price="0 €", free_sub="para siempre",
    free_items=["Hasta 5 fotos por sesión (o 5 clips en el modo solo vídeo)", "Todos los deportes y funciones de captura", "Fotos y vídeos guardados en tu iPhone"],
    pro_name="Smashot Completo", pro_price="19,99 €", pro_sub="pago único", pro_tag="Sin cuotas",
    pro_items=["Fotos y vídeos sin límite en todas las sesiones", "Sin suscripción y sin renovaciones", "Válido en tus dispositivos con el mismo ID de Apple", "Restaura la compra cuando cambies de iPhone"],
    price_fine="Precio en la App Store de España, IVA incluido. La compra la gestiona Apple y el importe aparece en la pantalla de confirmación antes de pagar. Disponible cuando la app llegue a la App Store.",
    price_amount="19.99", price_currency="EUR",
    privacy_h="Tu pista, tus fotos",
    privacy_p="Smashot no tiene cuenta, ni anuncios, ni envía tus imágenes a ningún sitio. El análisis se hace en el iPhone y todo se queda contigo.",
    privacy_link="Lee la política de privacidad",
    quote="Creado por alguien que pasó <span>22 años detrás de las cámaras de televisión</span> y juega al tenis desde hace 30.",
    author="Rodrigo Andreaza, creador de Smashot",
    creator_p="Smashot nace de la experiencia de quien ha hecho retransmisiones deportivas en directo y sabe qué hace buena una imagen de deporte: el momento del golpe, el encuadre y la luz.",
    stat1="años de pista", stat2="años de televisión",
    faq_h="Preguntas frecuentes",
    faq=[("¿Necesito un trípode?", "No. Basta con un apoyo firme desde donde la cámara te vea jugar: un soporte, la valla, el banco o el borde de la mesa. Funciona en vertical y en horizontal."),
         ("¿Funciona sin conexión?", "Sí. Todo el análisis se hace en el iPhone, así que Smashot funciona en la pista aunque no haya cobertura."),
         ("¿Qué iPhone necesito?", "Un iPhone con iOS 17 o posterior."),
         ("¿Es una suscripción?", "No. Smashot Completo es un pago único. Pagas una vez y lo usas sin límite, sin cuotas mensuales."),
         ("¿Puedo usarlo en más de un dispositivo?", "Sí, en los dispositivos con el mismo ID de Apple. En un iPhone nuevo, usa la opción de restaurar compras en los ajustes de la app."),
         ("¿Sirve para otros deportes?", "Sí. Nació en el tenis y sigue el cuerpo y el movimiento del brazo, así que funciona en pádel, pickleball, beach tennis, tenis de mesa y otros deportes con golpes rápidos."),
         ("¿Mis fotos van a algún servidor?", "No. Smashot no tiene cuenta ni servidor. Las fotos y los vídeos se quedan en la app hasta que los guardas en tu galería o los compartes."),
         ("¿Cuándo llega a la App Store?", "Smashot está en las últimas pruebas. Escríbenos para entrar en la beta y enterarte del lanzamiento antes que nadie.")],
    final_h="Sé de los primeros en probarlo",
    final_p="Smashot está en fase de pruebas. Escríbenos y recibe la invitación a la beta en tu iPhone.",
    final_btn="Quiero la invitación a la beta", final_small="Gratis para empezar. Sin suscripción.",
    mail_subject="Quiero probar Smashot",
    footer="© 2026 Smashot · Hecho en Porto Alegre, Brasil", privacy_word="Política de privacidad", contact="Contacto",
    banner="Esta página también está en español", banner_go="Ver en español",
    icon_alt="Icono de Smashot", lang_nav="Idioma",
    os="iOS 17 o posterior",
),
"en": dict(
    code="en", og_locale="en_US", path="/en/", privacy="/en/privacy", og="/og-en.png",
    label="English", short="EN",
    title="Smashot: the automatic tennis and pickleball photographer for iPhone",
    desc="Prop up your iPhone and play. Smashot recognizes your strokes and takes photos and videos on its own in tennis, pickleball, padel, beach tennis and table tennis. Free to start, one-time purchase to unlock everything.",
    og_title="Smashot: you play, it shoots",
    og_desc="Prop up your iPhone and play. Smashot photographs and films your best shots on its own. Free to start, no subscription.",
    nav_how="How it works", nav_price="Pricing", nav_faq="FAQ", nav_cta="Try it early",
    eyebrow="Automatic photographer for iPhone",
    h1="You play.<br><em>Smashot shoots.</em>",
    lead="Prop up your iPhone, start a session and go play. The app recognizes your movement and takes photos and videos at the right moment, with nobody holding the phone.",
    cta="Get early access", soon="Coming soon to the",
    note="Tennis, pickleball, padel, beach tennis, table tennis and more",
    price_line="Free to start · <b>$19.99</b> once to unlock everything · No subscription",
    trust=["Works offline", "No account", "No ads", "Photos stay on your iPhone"],
    hud_live="LIVE", hud_hit={"fh": "Shot detected · forehand", "bh": "Shot detected · backhand", "sv": "Shot detected · serve"},
    hud_count=("{n} photo", "{n} photos"), hud_real="Real photo from the app",
    hud_map="Tracking the body",
    frame_alt={"fh": "A real photo taken by Smashot: a forehand from the baseline.",
               "bh": "A real photo taken by Smashot: a backhand from the baseline.",
               "sv": "A real photo taken by Smashot: a serve."},
    car_label="Real photos taken with Smashot", car_dot="Show photo {n}",
    steps_h="Three steps. No photographer.",
    steps_p="No tripod with a timer, no asking a friend, no recording the whole practice to grab screenshots later.",
    steps=[("Prop up your iPhone", "On a stand, the fence, the bench or next to the table, anywhere it can see you play. Portrait or landscape."),
           ("Play", "Tap the button and go play. Smashot follows your movement and picks the best moments."),
           ("Post", "When you're done, the best photos and videos are set aside, ready for an Instagram crop.")],
    sports_h="Your sport, your photographer",
    sports_p="Where there's movement, there's a photo. Smashot tracks your body and the speed of your arm and fires at the peak of the play. It was born in racket sports and goes beyond them.",
    sports=[("Tennis", "Serve, forehand, backhand and volley"), ("Pickleball", "Serve, dink and attacks at the kitchen"),
            ("Padel", "Bandeja, víbora and net play"), ("Beach tennis", "Smash, serve and defense in the sand"),
            ("Table tennis", "Topspin and attacks at the table"), ("Badminton and squash", "Smash, drop shot and wall play"),
            ("Volleyball and beach volleyball", "Spike, serve and block"), ("Functional training", "Jumps, throws and explosive moves")],
    feat_h="A photographer's eye inside your iPhone",
    feat_p="Smashot uses real photography rules to decide when to shoot.",
    feats=[("A photo at the moment of contact", "It senses your movement speeding up and fires a burst just before impact, at 12 MP with a fast shutter."),
           ("Video of the whole play", "3 to 6 second clips with the windup, the shot and the follow-through. You can watch them in slow motion."),
           ("Only the best stay", "Blurry and repeated photos are discarded during the session. You choose among the good ones."),
           ("Crop ready to post", "A 4:5 frame you adjust with your finger and save at full resolution."),
           ("Pro composition", "Rule of thirds, room in the direction of the shot, the full body in frame and a well-lit face all count toward each photo's score."),
           ("Everything on your device", "Nothing is sent to servers. Photos only leave the app when you save or share them.")],
    price_h="One price, paid once",
    price_p="Start free. If you like it, unlock Smashot Full Access with a single payment. No subscription and no renewals.",
    free_name="Free", free_price="$0", free_sub="forever",
    free_items=["Up to 5 photos per session (or 5 clips in video-only mode)", "Every sport and capture feature", "Photos and videos stored on your iPhone"],
    pro_name="Smashot Full Access", pro_price="$19.99", pro_sub="one-time purchase", pro_tag="No monthly fee",
    pro_items=["Unlimited photos and videos in every session", "No subscription, no renewals", "Works on your devices with the same Apple ID", "Restore your purchase when you switch iPhones"],
    price_fine="US App Store price, before any sales tax. Apple handles the purchase and shows the amount on the confirmation screen before you pay. Available once the app is on the App Store.",
    price_amount="19.99", price_currency="USD",
    privacy_h="Your court, your photos",
    privacy_p="Smashot has no account and no ads, and it doesn't send your images anywhere. The analysis happens on your iPhone and everything stays with you.",
    privacy_link="Read the privacy policy",
    quote="Made by someone who spent <span>22 years behind TV cameras</span> and has played tennis for 30.",
    author="Rodrigo Andreaza, creator of Smashot",
    creator_p="Smashot comes from years of live sports broadcasting and knowing what makes a great sports image: the moment of the shot, the framing and the light.",
    stat1="years on court", stat2="years in TV",
    faq_h="Frequently asked questions",
    faq=[("Do I need a tripod?", "No. Any steady spot where the camera can see you play will do: a stand, the fence, the bench or the edge of the table. It works in portrait and landscape."),
         ("Does it work offline?", "Yes. All the analysis happens on your iPhone, so Smashot works on court even with no signal."),
         ("Which iPhones are supported?", "iPhones running iOS 17 or later."),
         ("Is it a subscription?", "No. Smashot Full Access is a one-time purchase. Pay once and use it without limits, with no monthly fee."),
         ("Can I use it on more than one device?", "Yes, on devices with the same Apple ID. On a new iPhone, use the restore purchases option in the app's settings."),
         ("Does it work for other sports?", "Yes. It started in tennis and follows your body and arm movement, so it works in pickleball, padel, beach tennis, table tennis and other sports with fast strokes."),
         ("Do my photos go to a server?", "No. Smashot has no account and no server. Photos and videos stay in the app until you save them to your library or share them."),
         ("When will it be on the App Store?", "Smashot is in final testing. Email us to join the beta and hear about the launch first.")],
    final_h="Be one of the first to try it",
    final_p="Smashot is in testing. Send an email and get a beta invite on your iPhone.",
    final_btn="Get a beta invite", final_small="Free to start. No subscription.",
    mail_subject="I want to try Smashot",
    footer="© 2026 Smashot · Made in Porto Alegre, Brazil", privacy_word="Privacy policy", contact="Contact",
    banner="This page is also in English", banner_go="Read in English",
    icon_alt="Smashot icon", lang_nav="Language",
    os="iOS 17 or later",
),
}

FEAT_ICONS = [
    '<circle cx="12" cy="12" r="9"/><path d="M12 3v4M12 17v4M3 12h4M17 12h4"/>',
    '<rect x="3" y="6" width="13" height="12" rx="2"/><path d="M16 10l5-3v10l-5-3z"/>',
    '<path d="M4 7h16M4 12h10M4 17h6"/><path d="M17 15l2 2 3-4"/>',
    '<rect x="6" y="3" width="12" height="18" rx="2"/><path d="M9 3v3M15 18v3"/>',
    '<path d="M3 12h18M12 3a14 14 0 010 18M12 3a14 14 0 000 18"/><circle cx="12" cy="12" r="9"/>',
    '<path d="M12 3l7 3v6c0 4.5-3 7.5-7 9-4-1.5-7-4.5-7-9V6z"/>',
]

APPLE = ('<svg width="18" height="22" viewBox="0 0 17 21" fill="#fff" aria-hidden="true"><path d="M14.1 11.2c0-2.6 2.1-3.8 2.2-3.9-1.2-1.8-3.1-2-3.8-2-1.6-.2-3.1.9-3.9.9-.8 0-2-.9-3.4-.9C3.5 5.4 1.8 6.4.9 8c-1.8 3.2-.5 7.9 1.3 10.5.9 1.3 1.9 2.7 3.2 2.6 1.3-.1 1.8-.8 3.3-.8s2 .8 3.4.8c1.4 0 2.3-1.3 3.1-2.6 1-1.5 1.4-2.9 1.4-3-.1 0-2.6-1-2.5-4.3zM11.6 3.4c.7-.9 1.2-2 1.1-3.2-1 0-2.3.7-3 1.6-.7.8-1.2 2-1.1 3.1 1.1.1 2.3-.6 3-1.5z"/></svg>')

CHECK = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>'

CSS = """
:root{--navy:#0A1B33;--teal:#12506E;--lime:#D9F53D;--ink:#E9EEF5;--muted:#A6B6CB;--card:#10243F;--line:rgba(255,255,255,.09)}
*{box-sizing:border-box}
html{scroll-behavior:smooth;scroll-padding-top:72px}
body{margin:0;font:16px/1.6 Inter,system-ui,-apple-system,sans-serif;color:var(--ink);background:var(--navy);-webkit-font-smoothing:antialiased}
a{color:inherit}
img,svg{max-width:100%}
.wrap{max-width:1120px;margin:0 auto;padding:0 22px}
h1,h2,h3{font-family:Poppins,Inter,sans-serif;line-height:1.1;margin:0}
.skip{position:absolute;left:-9999px}.skip:focus{left:12px;top:12px;z-index:99;background:#fff;color:#000;padding:8px 12px;border-radius:8px}
:focus-visible{outline:3px solid var(--lime);outline-offset:3px}
/* aviso de idioma */
.langbar{display:none;background:var(--lime);color:var(--navy);font:600 14px Poppins,sans-serif}
.langbar.show{display:block}
.langbar .wrap{display:flex;gap:14px;align-items:center;justify-content:center;min-height:44px;flex-wrap:wrap}
.langbar a{font-weight:700}
.langbar button{background:none;border:0;font:inherit;color:inherit;cursor:pointer;font-size:20px;line-height:1;padding:4px 8px}
/* nav */
nav{position:sticky;top:0;z-index:20;background:rgba(10,27,51,.85);backdrop-filter:blur(10px);-webkit-backdrop-filter:blur(10px);border-bottom:1px solid var(--line)}
nav .wrap{display:flex;align-items:center;gap:22px;height:64px}
.brand{display:flex;align-items:center;gap:10px;font:700 20px Poppins,sans-serif;text-decoration:none;margin-right:auto}
.brand img{width:34px;height:34px;border-radius:9px}
.links{display:flex;gap:22px;font-size:15px}
.links a{text-decoration:none;color:var(--muted)}.links a:hover{color:#fff}
.langs{display:flex;gap:2px;font:600 13px Poppins,sans-serif}
.langs a{text-decoration:none;color:var(--muted);padding:4px 7px;border-radius:7px}
.langs a[aria-current]{color:var(--navy);background:rgba(255,255,255,.85)}
.nav-cta{font:600 14px Poppins,sans-serif;text-decoration:none;padding:9px 16px;border-radius:999px;background:var(--lime);color:var(--navy);white-space:nowrap}
/* hero */
.hero{position:relative;overflow:hidden;padding:64px 0 72px;background:radial-gradient(900px 500px at 78% 30%,rgba(217,245,61,.13),transparent 60%),linear-gradient(160deg,var(--navy) 0%,#0c2645 55%,var(--teal) 130%)}
.hero .wrap{display:grid;grid-template-columns:1fr 1.05fr;gap:48px;align-items:center}
.eyebrow{display:inline-flex;align-items:center;gap:8px;font-size:13px;font-weight:600;letter-spacing:.04em;text-transform:uppercase;color:var(--lime);background:rgba(217,245,61,.1);border:1px solid rgba(217,245,61,.25);padding:6px 12px;border-radius:999px}
.hero h1{font-size:clamp(40px,5.6vw,66px);font-weight:800;margin:20px 0 18px;letter-spacing:-.02em}
.hero h1 em{font-style:normal;color:var(--lime)}
.lead{font-size:19px;color:var(--muted);max-width:520px;margin:0 0 28px}
.ctas{display:flex;flex-wrap:wrap;gap:12px;align-items:center}
.btn{display:inline-flex;align-items:center;gap:10px;font:600 16px Poppins,sans-serif;text-decoration:none;padding:14px 22px;border-radius:14px}
.btn-primary{background:var(--lime);color:var(--navy);box-shadow:0 10px 30px rgba(217,245,61,.18)}
.btn-primary:hover{filter:brightness(1.05)}
.btn-ghost{border:1px solid rgba(255,255,255,.22);color:#fff}
.btn small{display:block;font-size:11px;font-weight:500;opacity:.75;line-height:1}
.note{font-size:14px;color:var(--muted);margin:18px 0 0}
.note b{color:#fff}
/* quadro da câmera */
.frame{position:relative;margin:0;border-radius:22px;overflow:hidden;aspect-ratio:4/3;background:#0c1d30;box-shadow:0 40px 90px rgba(0,0,0,.5),0 0 0 1px rgba(255,255,255,.08)}
.frame img{position:absolute;inset:0;display:block;width:100%;height:100%;object-fit:cover;opacity:0;transition:opacity .25s}.frame img.on{opacity:1}.frame::after{content:"";position:absolute;inset:10px;z-index:2;pointer-events:none;border-radius:14px;background:linear-gradient(#fff,#fff) 0 0/26px 3px,linear-gradient(#fff,#fff) 0 0/3px 26px,linear-gradient(#fff,#fff) 100% 0/26px 3px,linear-gradient(#fff,#fff) 100% 0/3px 26px,linear-gradient(#fff,#fff) 0 100%/26px 3px,linear-gradient(#fff,#fff) 0 100%/3px 26px,linear-gradient(#fff,#fff) 100% 100%/26px 3px,linear-gradient(#fff,#fff) 100% 100%/3px 26px;background-repeat:no-repeat;opacity:0}.frame.take::after{animation:snap .5s ease-out}@keyframes snap{0%{opacity:.95;transform:scale(1.06)}60%{opacity:.9;transform:scale(1)}100%{opacity:0;transform:scale(1)}}.frame.take .flash{animation:shot .45s ease-out}@keyframes shot{0%{opacity:.85}100%{opacity:0}}.frame.take .hud-hit{animation:pop .45s ease-out}@keyframes pop{0%{transform:scale(.8);opacity:0}60%{transform:scale(1.08);opacity:1}100%{transform:scale(1)}}.map{position:absolute;inset:0;width:100%;height:100%;z-index:1;pointer-events:none;opacity:0;transition:opacity .25s}.map.on{opacity:1}.map .th{stroke:rgba(255,255,255,.25);stroke-width:2}.map .bx{fill:none;stroke:rgba(255,214,10,.7);stroke-width:3}.map .sk{stroke:#30d158;fill:#30d158;transition:stroke .2s,fill .2s}.map.fire .sk{stroke:#ffd60a;fill:#ffd60a}.map .gl{stroke-width:15;opacity:.45;stroke-linecap:round}.map .bn{stroke-width:5;opacity:.85;stroke-linecap:round}.map .jt{fill-opacity:.45;stroke-width:3}.hud-hit.scan{color:#fff;border-color:rgba(255,255,255,.35)}.hud-real{bottom:14px;left:14px;color:#fff}.dots{display:flex;justify-content:center;gap:8px;margin-top:14px}.dots button{width:9px;height:9px;padding:0;border:0;border-radius:999px;background:rgba(255,255,255,.28);cursor:pointer;transition:width .25s,background .25s}.dots button[aria-current="true"]{width:26px;background:var(--lime)}
.hud{position:absolute;z-index:2;font:600 12.5px Poppins,sans-serif;padding:6px 11px;border-radius:999px;background:rgba(10,27,51,.72);backdrop-filter:blur(6px);-webkit-backdrop-filter:blur(6px)}
.hud-live{top:14px;left:14px;color:#fff;letter-spacing:.06em}
.hud-live i{display:inline-block;width:8px;height:8px;border-radius:50%;background:#ff4d4d;margin-right:7px;animation:blink 1.4s infinite}
.hud-hit{top:14px;right:14px;color:var(--lime);border:1px solid rgba(217,245,61,.5)}
.hud-count{bottom:14px;right:14px;color:#fff}
.flash{position:absolute;inset:0;background:#fff;opacity:0;z-index:1;pointer-events:none}
@keyframes blink{50%{opacity:.25}}
@media (prefers-reduced-motion:reduce){.frame.take .flash,.frame.take::after,.frame.take .hud-hit,.hud-live i{animation:none}.frame img,.map,.map .sk{transition:none}}
.trust{border-bottom:1px solid var(--line);background:#081628}
.trust ul{list-style:none;margin:0;padding:16px 0;display:flex;flex-wrap:wrap;gap:10px 30px;justify-content:center;font-size:14.5px;color:var(--muted)}
.trust li{display:flex;align-items:center;gap:8px}
.trust svg{width:18px;height:18px;stroke:var(--lime);fill:none;stroke-width:2.4;stroke-linecap:round;stroke-linejoin:round}
/* seções */
section{padding:88px 0}
.sec-head{max-width:660px;margin-bottom:44px}
.sec-head h2{font-size:clamp(30px,4vw,42px);font-weight:700;margin-bottom:12px}
.sec-head p{color:var(--muted);font-size:18px;margin:0}
.center{text-align:center;margin-left:auto;margin-right:auto}
.steps{display:grid;grid-template-columns:repeat(3,1fr);gap:20px;counter-reset:s}
.step{background:var(--card);border:1px solid var(--line);border-radius:20px;padding:28px}
.num{display:inline-grid;place-items:center;width:40px;height:40px;border-radius:12px;background:var(--lime);color:var(--navy);font:800 18px Poppins,sans-serif;margin-bottom:18px}
.step h3{font-size:21px;margin-bottom:8px}
.step p{color:var(--muted);margin:0}
.features{display:grid;grid-template-columns:repeat(3,1fr);gap:20px}
.feat{padding:26px;border-radius:20px;background:linear-gradient(180deg,rgba(255,255,255,.04),rgba(255,255,255,.01));border:1px solid var(--line)}
.feat svg{width:30px;height:30px;stroke:var(--lime);fill:none;stroke-width:1.8;stroke-linecap:round;stroke-linejoin:round;margin-bottom:14px}
.feat h3{font-size:18px;margin-bottom:6px}
.feat p{color:var(--muted);margin:0;font-size:15px}
.alt{background:#081628}
.sports{display:grid;grid-template-columns:repeat(4,1fr);gap:14px}
.sport{padding:22px 18px;border-radius:18px;background:var(--card);border:1px solid var(--line);border-top:3px solid var(--lime)}
.sport b{display:block;font:700 19px Poppins,sans-serif;margin-bottom:6px;line-height:1.2}
.sport span{color:var(--muted);font-size:14px}
/* preço */
.plans{display:grid;grid-template-columns:1fr 1fr;gap:22px;max-width:860px;margin:0 auto}
.plan{position:relative;padding:32px;border-radius:24px;background:var(--card);border:1px solid var(--line)}
.plan.pro{background:linear-gradient(180deg,rgba(217,245,61,.10),rgba(217,245,61,.02)),var(--card);border:1.5px solid rgba(217,245,61,.6)}
.plan h3{font-size:20px;margin-bottom:14px}
.tag{position:absolute;top:-13px;right:24px;font:700 12px Poppins,sans-serif;text-transform:uppercase;letter-spacing:.05em;background:var(--lime);color:var(--navy);padding:6px 12px;border-radius:999px}
.amount{font:800 44px Poppins,sans-serif;color:#fff;line-height:1}
.per{display:block;color:var(--muted);font-size:14px;margin:6px 0 22px}
.plan ul{list-style:none;padding:0;margin:0;display:grid;gap:12px}
.plan li{display:flex;gap:10px;align-items:flex-start}
.plan li svg{flex:none;width:20px;height:20px;margin-top:2px;stroke:var(--lime);fill:none;stroke-width:2.4;stroke-linecap:round;stroke-linejoin:round}
.fine{max-width:860px;margin:22px auto 0;text-align:center;color:var(--muted);font-size:13.5px}
/* privacidade e criador */
.privacy{display:grid;grid-template-columns:auto 1fr;gap:28px;align-items:center;background:var(--card);border:1px solid var(--line);border-radius:24px;padding:36px}
.privacy .lock{width:72px;height:72px;border-radius:20px;background:rgba(217,245,61,.12);display:grid;place-items:center}
.privacy .lock svg{width:36px;height:36px;stroke:var(--lime);fill:none;stroke-width:1.8}
.privacy h3{font-size:24px;margin-bottom:8px}
.privacy p{margin:0;color:var(--muted)}
.creator{display:grid;grid-template-columns:1fr 1fr;gap:48px;align-items:center}
.quote{font:600 24px/1.35 Poppins,sans-serif;margin:0 0 10px}
.quote span{color:var(--lime)}
.creator p{color:var(--muted)}
.stat-row{display:flex;gap:28px;margin-top:22px}
.stat b{display:block;font:800 36px Poppins,sans-serif;color:#fff}
.stat span{color:var(--muted);font-size:14px}
/* dúvidas */
.faq{max-width:820px;margin:0 auto;display:grid;gap:12px}
.faq details{background:var(--card);border:1px solid var(--line);border-radius:16px;padding:0 22px}
.faq summary{cursor:pointer;list-style:none;font:600 17px Poppins,sans-serif;padding:18px 30px 18px 0;position:relative}
.faq summary::-webkit-details-marker{display:none}
.faq summary::after{content:"+";position:absolute;right:0;top:12px;font-size:26px;color:var(--lime);transition:transform .2s}
.faq details[open] summary::after{transform:rotate(45deg)}
.faq details p{margin:0 0 18px;color:var(--muted)}
/* final */
.final{text-align:center;padding:96px 0;background:radial-gradient(700px 380px at 50% 0%,rgba(217,245,61,.16),transparent 70%)}
.final img{width:84px;height:84px;border-radius:20px;margin-bottom:22px}
.final h2{font-size:clamp(32px,5vw,52px);font-weight:800;margin-bottom:14px}
.final p{color:var(--muted);font-size:18px;margin:0 0 28px}
.final .small{font-size:14px;margin:16px 0 0}
footer{border-top:1px solid var(--line);padding:28px 0;color:var(--muted);font-size:14px}
footer .wrap{display:flex;flex-wrap:wrap;gap:16px;justify-content:space-between}
footer a{color:var(--muted)}
@media (max-width:960px){.links{display:none}}
@media (max-width:860px){
  .hero{padding:40px 0 56px}
  .hero .wrap,.creator{grid-template-columns:1fr;gap:36px}
  .steps,.features,.plans{grid-template-columns:1fr}
  .sports{grid-template-columns:1fr 1fr}
  .privacy{grid-template-columns:1fr;padding:28px}
  section{padding:64px 0}
  .lead{font-size:17.5px}
}
@media (max-width:520px){
  nav .wrap{gap:10px}
  .brand span{display:none}
  .nav-cta{padding:8px 13px;font-size:13px}
  .ctas .btn{flex:1 1 100%;justify-content:center}
  .hud{font-size:11px;padding:5px 9px}
  .hud-count{display:none}
  .sport{padding:18px 14px}.sport b{font-size:17px}
  .amount{font-size:38px}
}
"""

LANG_JS = """
(function(){
  var here=document.documentElement.getAttribute('data-l');
  var pages={pt:'/',es:'/es/',en:'/en/'};
  var bar=document.querySelector('.langbar');
  try{if(localStorage.getItem('smashot-lang-ok'))return;}catch(e){}
  var want=(navigator.languages&&navigator.languages[0]||navigator.language||'').slice(0,2).toLowerCase();
  if(!pages[want]||want===here)return;
  var t=bar.querySelector('[data-'+want+']');
  if(!t)return;
  t.hidden=false;bar.classList.add('show');
  bar.querySelector('button').onclick=function(){bar.classList.remove('show');try{localStorage.setItem('smashot-lang-ok','1')}catch(e){}};
})();
"""


def esc(s):
    return html.escape(s, quote=True)


def mailto(L):
    from urllib.parse import quote
    return f"mailto:{CONTACT}?subject={quote(L['mail_subject'])}"


def alternates():
    out = [f'<link rel="alternate" hreflang="{v["code"]}" href="{BASE}{v["path"]}">' for v in LANGS.values()]
    out.append(f'<link rel="alternate" hreflang="x-default" href="{BASE}/en/">')
    return "\n".join(out)


def jsonld(key, L):
    app = {
        "@context": "https://schema.org", "@type": "MobileApplication",
        "name": "Smashot", "operatingSystem": L["os"], "applicationCategory": "PhotographyApplication",
        "description": L["desc"], "inLanguage": L["code"], "url": BASE + L["path"],
        "image": BASE + "/icon.png",
        "author": {"@type": "Person", "name": "Rodrigo Andreaza"},
        "offers": [
            {"@type": "Offer", "name": L["free_name"], "price": "0", "priceCurrency": L["price_currency"]},
            {"@type": "Offer", "name": L["pro_name"], "price": L["price_amount"], "priceCurrency": L["price_currency"]},
        ],
    }
    faq = {
        "@context": "https://schema.org", "@type": "FAQPage",
        "mainEntity": [{"@type": "Question", "name": q, "acceptedAnswer": {"@type": "Answer", "text": a}} for q, a in L["faq"]],
    }
    dump = lambda o: json.dumps(o, ensure_ascii=False).replace("</", "<\\/")
    return f'<script type="application/ld+json">{dump(app)}</script>\n<script type="application/ld+json">{dump(faq)}</script>'


GEO = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "shots-overlay.json")))

def map_svg(name, first):
    """Mapeamento do corpo como o app desenha (terços, caixa do corpo, esqueleto verde que fica amarelo ao disparar)."""
    g = GEO[name.split("-")[1].split(".")[0]]
    th = "".join(f'<line class="th" x1="{x}" y1="0" x2="{x}" y2="900"/>' for x in (400, 800)) + \
         "".join(f'<line class="th" x1="0" y1="{y}" x2="1200" y2="{y}"/>' for y in (300, 600))
    x0, y0, x1, y1 = g["box"]
    bones = "".join(f'<line x1="{a}" y1="{b}" x2="{c}" y2="{d}"/>' for a, b, c, d in g["bones"])
    joints = "".join(f'<circle cx="{x}" cy="{y}" r="7"/>' for x, y in g["joints"])
    return (f'<svg class="map{" on" if first else ""}" viewBox="0 0 1200 900" preserveAspectRatio="xMidYMid slice" aria-hidden="true">'
            f'{th}<rect class="bx" x="{x0}" y="{y0}" width="{round(x1 - x0, 1)}" height="{round(y1 - y0, 1)}"/>'
            f'<g class="sk"><g class="gl" filter="url(#mapglow)">{bones}</g><g class="bn">{bones}</g><g class="jt">{joints}</g></g></svg>')

CAROUSEL_JS = r"""(function(){var f=document.querySelector('.frame');if(!f)return;
var imgs=f.querySelectorAll('img'),maps=f.querySelectorAll('.map'),dots=document.querySelectorAll('.dots button'),
box=f.querySelector('.hud-hit'),hit=box.querySelector('span'),cnt=f.querySelector('.hud-count'),
i=0,taken=0,tn=null,t1=null,t2=null,paused=false,
MAP=2000,FIRE=1500,STEP=3400,
still=window.matchMedia&&matchMedia('(prefers-reduced-motion: reduce)').matches;
function take(){maps[i].classList.remove('on','fire');box.classList.remove('scan');hit.textContent=imgs[i].dataset.hit;
taken++;cnt.textContent=(taken==1?f.dataset.one:f.dataset.many).replace('{n}',taken);
f.classList.remove('take');void f.offsetWidth;f.classList.add('take');}
function next(){clearTimeout(tn);if(!still&&!paused&&!document.hidden)tn=setTimeout(function(){show(i+1)},STEP);}
function show(n){clearTimeout(t1);clearTimeout(t2);
imgs[i].classList.remove('on');maps[i].classList.remove('on','fire');dots[i].removeAttribute('aria-current');
i=(n+imgs.length)%imgs.length;imgs[i].classList.add('on');dots[i].setAttribute('aria-current','true');
f.classList.remove('take');next();
if(still){take();return;}
maps[i].classList.add('on');box.classList.add('scan');hit.textContent=f.dataset.map;
t1=setTimeout(function(){maps[i].classList.add('fire')},FIRE);t2=setTimeout(take,MAP);}
dots.forEach(function(d,k){d.addEventListener('click',function(){if(k!=i)show(k)})});
var x0=null;f.addEventListener('pointerdown',function(e){x0=e.clientX});
f.addEventListener('pointerup',function(e){if(x0===null)return;var dx=e.clientX-x0;x0=null;if(Math.abs(dx)>40)show(i+(dx<0?1:-1))});
f.addEventListener('mouseenter',function(){paused=true;clearTimeout(tn)});f.addEventListener('mouseleave',function(){paused=false;next()});
document.addEventListener('visibilitychange',function(){document.hidden?clearTimeout(tn):next()});
show(0);})();"""

def page(key):
    L = LANGS[key]
    langs_nav = "".join(
        f'<a href="{v["path"]}" hreflang="{v["code"]}" lang="{v["code"]}"'
        + (' aria-current="page"' if k == key else "") + f' title="{esc(v["label"])}">{v["short"]}</a>'
        for k, v in LANGS.items())
    banner_links = "".join(
        f'<span data-{k} hidden lang="{v["code"]}">{esc(v["banner"])} · <a href="{v["path"]}">{esc(v["banner_go"])} →</a></span>'
        for k, v in LANGS.items() if k != key)
    trust = "".join(f"<li>{CHECK}{esc(t)}</li>" for t in L["trust"])
    steps = "".join(f'<div class="step"><span class="num">{i}</span><h3>{esc(h)}</h3><p>{esc(p)}</p></div>'
                    for i, (h, p) in enumerate(L["steps"], 1))
    sports = "".join(f'<div class="sport"><b>{esc(h)}</b><span>{esc(p)}</span></div>' for h, p in L["sports"])
    feats = "".join(f'<div class="feat"><svg viewBox="0 0 24 24" aria-hidden="true">{FEAT_ICONS[i]}</svg><h3>{esc(h)}</h3><p>{esc(p)}</p></div>'
                    for i, (h, p) in enumerate(L["feats"]))
    li = lambda items: "".join(f"<li>{CHECK}<span>{esc(t)}</span></li>" for t in items)
    faq = "".join(f"<details><summary>{esc(q)}</summary><p>{esc(a)}</p></details>" for q, a in L["faq"])
    mail = esc(mailto(L))
    slides = "\n    ".join(
        f'<img src="/{f}" alt="{esc(L["frame_alt"][k])}" width="1200" height="900" data-hit="{esc(L["hud_hit"][k])}"'
        + (' class="on" fetchpriority="high"' if i == 0 else ' loading="lazy" decoding="async"') + ">"
        for i, (f, k) in enumerate(SHOTS))
    maps = "\n    ".join(map_svg(f, i == 0) for i, (f, k) in enumerate(SHOTS))
    dots = "".join(f'<button type="button" aria-label="{esc(L["car_dot"].format(n=i))}"' + (' aria-current="true"' if i == 1 else "") + "></button>"
                   for i in range(1, len(SHOTS) + 1))
    return f"""<!DOCTYPE html>
<html lang="{L['code']}" data-l="{key}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{esc(L['title'])}</title>
<meta name="description" content="{esc(L['desc'])}">
<link rel="canonical" href="{BASE}{L['path']}">
{alternates()}
<meta name="theme-color" content="#0A1B33">
<meta property="og:type" content="website">
<meta property="og:site_name" content="Smashot">
<meta property="og:locale" content="{L['og_locale']}">
<meta property="og:url" content="{BASE}{L['path']}">
<meta property="og:title" content="{esc(L['og_title'])}">
<meta property="og:description" content="{esc(L['og_desc'])}">
<meta property="og:image" content="{BASE}{L['og']}">
<meta property="og:image:width" content="1200">
<meta property="og:image:height" content="630">
<meta name="twitter:card" content="summary_large_image">
<meta name="twitter:title" content="{esc(L['og_title'])}">
<meta name="twitter:description" content="{esc(L['og_desc'])}">
<meta name="twitter:image" content="{BASE}{L['og']}">
<link rel="icon" href="/icon.png">
<link rel="apple-touch-icon" href="/icon.png">
<link rel="preload" as="image" href="/{SHOTS[0][0]}">
<link rel="preconnect" href="https://fonts.googleapis.com">
<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
<link href="https://fonts.googleapis.com/css2?family=Poppins:wght@500;600;700;800&family=Inter:wght@400;500;600&display=swap" rel="stylesheet">
<style>{CSS}</style>
{jsonld(key, L)}
</head>
<body>
<a class="skip" href="#main">Smashot</a>
<div class="langbar" role="region" aria-label="{esc(L['lang_nav'])}"><div class="wrap">{banner_links}<button type="button" aria-label="OK">×</button></div></div>

<nav aria-label="Smashot"><div class="wrap">
  <a class="brand" href="{L['path']}"><img src="/icon.png" alt="" width="34" height="34"><span>Smashot</span></a>
  <div class="links"><a href="#como">{esc(L['nav_how'])}</a><a href="#preco">{esc(L['nav_price'])}</a><a href="#duvidas">{esc(L['nav_faq'])}</a></div>
  <div class="langs" role="navigation" aria-label="{esc(L['lang_nav'])}">{langs_nav}</div>
  <a class="nav-cta" href="#beta">{esc(L['nav_cta'])}</a>
</div></nav>

<main id="main">
<header class="hero"><div class="wrap">
  <div>
    <span class="eyebrow">{esc(L['eyebrow'])}</span>
    <h1>{L['h1']}</h1>
    <p class="lead">{esc(L['lead'])}</p>
    <div class="ctas">
      <a class="btn btn-primary" href="#beta">{esc(L['cta'])}</a>
      <span class="btn btn-ghost">{APPLE}<span><small>{esc(L['soon'])}</small>App Store</span></span>
    </div>
    <p class="note">{esc(L['note'])}<br>{L['price_line']}</p>
  </div>
  <div class="shots">
  <figure class="frame" role="group" aria-roledescription="carousel" aria-label="{esc(L['car_label'])}" data-one="{esc(L['hud_count'][0])}" data-many="{esc(L['hud_count'][1])}" data-map="{esc(L['hud_map'])}">
    {slides}
    <svg width="0" height="0" style="position:absolute" aria-hidden="true"><filter id="mapglow" x="-20%" y="-20%" width="140%" height="140%"><feGaussianBlur stdDeviation="7"/></filter></svg>
    {maps}
    <span class="hud hud-live"><i></i>{esc(L['hud_live'])}</span>
    <span class="hud hud-hit scan">● <span>{esc(L['hud_map'])}</span></span>
    <span class="hud hud-real">{esc(L['hud_real'])}</span>
    <span class="hud hud-count">{esc(L['hud_count'][1].format(n=0))}</span>
    <div class="flash"></div>
  </figure>
  <div class="dots">{dots}</div>
  </div>
</div></header>

<div class="trust"><div class="wrap"><ul>{trust}</ul></div></div>

<section id="como"><div class="wrap">
  <div class="sec-head"><h2>{esc(L['steps_h'])}</h2><p>{esc(L['steps_p'])}</p></div>
  <div class="steps">{steps}</div>
</div></section>

<section class="alt" id="esportes"><div class="wrap">
  <div class="sec-head"><h2>{esc(L['sports_h'])}</h2><p>{esc(L['sports_p'])}</p></div>
  <div class="sports">{sports}</div>
</div></section>

<section><div class="wrap">
  <div class="sec-head"><h2>{esc(L['feat_h'])}</h2><p>{esc(L['feat_p'])}</p></div>
  <div class="features">{feats}</div>
</div></section>

<section class="alt" id="preco"><div class="wrap">
  <div class="sec-head center"><h2>{esc(L['price_h'])}</h2><p>{esc(L['price_p'])}</p></div>
  <div class="plans">
    <div class="plan"><h3>{esc(L['free_name'])}</h3><span class="amount">{esc(L['free_price'])}</span><span class="per">{esc(L['free_sub'])}</span><ul>{li(L['free_items'])}</ul></div>
    <div class="plan pro"><span class="tag">{esc(L['pro_tag'])}</span><h3>{esc(L['pro_name'])}</h3><span class="amount">{esc(L['pro_price'])}</span><span class="per">{esc(L['pro_sub'])}</span><ul>{li(L['pro_items'])}</ul></div>
  </div>
  <p class="fine">{esc(L['price_fine'])}</p>
</div></section>

<section><div class="wrap">
  <div class="privacy">
    <div class="lock"><svg viewBox="0 0 24 24" aria-hidden="true"><rect x="5" y="11" width="14" height="10" rx="2"/><path d="M8 11V8a4 4 0 018 0v3"/></svg></div>
    <div><h3>{esc(L['privacy_h'])}</h3><p>{esc(L['privacy_p'])} <a href="{L['privacy']}">{esc(L['privacy_link'])}</a>.</p></div>
  </div>
</div></section>

<section class="alt"><div class="wrap creator">
  <div><p class="quote">{L['quote']}</p><p>{esc(L['author'])}</p></div>
  <div>
    <p>{esc(L['creator_p'])}</p>
    <div class="stat-row"><div class="stat"><b>30</b><span>{esc(L['stat1'])}</span></div><div class="stat"><b>22</b><span>{esc(L['stat2'])}</span></div></div>
  </div>
</div></section>

<section id="duvidas"><div class="wrap">
  <div class="sec-head center"><h2>{esc(L['faq_h'])}</h2></div>
  <div class="faq">{faq}</div>
</div></section>

<section class="final" id="beta"><div class="wrap">
  <img src="/icon.png" alt="{esc(L['icon_alt'])}" width="84" height="84" loading="lazy">
  <h2>{esc(L['final_h'])}</h2>
  <p>{esc(L['final_p'])}</p>
  <a class="btn btn-primary" href="{mail}">{esc(L['final_btn'])}</a>
  <p class="small">{esc(L['final_small'])}</p>
</div></section>
</main>

<footer><div class="wrap">
  <span>{esc(L['footer'])}</span>
  <span><a href="{L['privacy']}">{esc(L['privacy_word'])}</a> · <a href="mailto:{CONTACT}">{esc(L['contact'])}</a> · {" · ".join(f'<a href="{v["path"]}" hreflang="{v["code"]}">{esc(v["label"])}</a>' for v in LANGS.values())}</span>
</div></footer>
<script>{LANG_JS}</script>
<script>{CAROUSEL_JS}</script>
</body>
</html>
"""


def main():
    for key, L in LANGS.items():
        out = ROOT / L["path"].strip("/") / "index.html" if L["path"] != "/" else ROOT / "index.html"
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_text(page(key), encoding="utf-8")
        print("ok", out.relative_to(ROOT.parent))
    urls = [(v["path"], v) for v in LANGS.values()] + [(v["privacy"], v) for v in LANGS.values()]
    sm = ['<?xml version="1.0" encoding="UTF-8"?>',
          '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9" xmlns:xhtml="http://www.w3.org/1999/xhtml">']
    for path, _ in urls:
        sm.append(f"  <url><loc>{BASE}{path}</loc>")
        group = "path" if path in [v["path"] for v in LANGS.values()] else "privacy"
        for v in LANGS.values():
            sm.append(f'    <xhtml:link rel="alternate" hreflang="{v["code"]}" href="{BASE}{v[group]}"/>')
        sm.append("  </url>")
    sm.append("</urlset>")
    (ROOT / "sitemap.xml").write_text("\n".join(sm) + "\n", encoding="utf-8")
    (ROOT / "robots.txt").write_text(f"User-agent: *\nAllow: /\n\nSitemap: {BASE}/sitemap.xml\n", encoding="utf-8")
    print("ok sitemap.xml robots.txt")


if __name__ == "__main__":
    main()
