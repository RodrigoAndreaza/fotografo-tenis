import os, sys
S = [
 ("app_name", "Smashot", "Smashot", "Smashot"),
 ("camera_denied", "Permita o acesso à câmera para o Smashot fotografar.", "Allow camera access so Smashot can take photos.", "Permite el acceso a la cámara para que Smashot pueda fotografiar."),
 ("camera_allow", "Permitir câmera", "Allow camera", "Permitir cámara"),
 ("camera_settings", "Abrir configurações", "Open settings", "Abrir configuración"),
 ("ready", "Pronto", "Ready", "Listo"),
 ("session_counter", "%1$d fotos guardadas\n%2$d descartadas", "%1$d photos kept\n%2$d discarded", "%1$d fotos guardadas\n%2$d descartadas"),
 ("free_counter", "Grátis: %1$d de %2$d", "Free: %1$d of %2$d", "Gratis: %1$d de %2$d"),
 ("settings", "Ajustes", "Settings", "Ajustes"),
 ("gallery", "Galeria", "Gallery", "Galería"),
 ("start_stop", "Iniciar ou parar a sessão", "Start or stop the session", "Iniciar o detener la sesión"),
 ("full_unlocked", "Acesso completo liberado", "Full access unlocked", "Acceso completo desbloqueado"),
 ("unlock_full_price", "Liberar acesso completo (%s)", "Unlock full access (%s)", "Desbloquear acceso completo (%s)"),
 ("unlock_full", "Liberar acesso completo", "Unlock full access", "Desbloquear acceso completo"),
 ("restore", "Restaurar compras", "Restore purchases", "Restaurar compras"),
 ("smashot_full", "Smashot Completo", "Smashot Full Access", "Smashot Completo"),
 ("free_footer", "Grátis: até %d fotos por sessão. Com a compra única, sem limite e sem mensalidade.", "Free: up to %d photos per session. With the one-time purchase, no limit and no monthly fee.", "Gratis: hasta %d fotos por sesión. Con la compra única, sin límite y sin cuota mensual."),
 ("camera_section", "Câmera", "Camera", "Cámara"),
 ("shutter", "Obturador", "Shutter", "Obturador"),
 ("shutter_auto_note", "Este aparelho não permite controle manual do sensor: a exposição fica automática.", "This phone doesn't allow manual sensor control, so exposure stays automatic.", "Este teléfono no permite control manual del sensor: la exposición queda automática."),
 ("burst_count", "Fotos por rajada: %d", "Photos per burst: %d", "Fotos por ráfaga: %d"),
 ("threshold", "Exigência do fotógrafo: %d", "Photographer's standard: %d", "Exigencia del fotógrafo: %d"),
 ("sensitivity", "Sensibilidade ao golpe: %s×", "Shot sensitivity: %s×", "Sensibilidad al golpe: %s×"),
 ("decision", "Decisão", "Decision", "Decisión"),
 ("decision_footer", "Exigência maior = menos fotos, só os melhores momentos. Aumente a sensibilidade se golpes não estiverem sendo reconhecidos.", "Higher standard = fewer photos, only the best moments. Raise the sensitivity if shots aren't being recognized.", "Más exigencia = menos fotos, solo los mejores momentos. Sube la sensibilidad si no se reconocen los golpes."),
 ("auto_curation", "Curadoria automática", "Automatic curation", "Selección automática"),
 ("keep_best", "Guardar as %d melhores por sessão", "Keep the best %d per session", "Guardar las %d mejores por sesión"),
 ("photo_selection", "Seleção das fotos", "Photo selection", "Selección de fotos"),
 ("selection_footer", "Durante a sessão o app fica só com a foto mais nítida de cada rajada, apaga as tremidas e mantém as melhores, variando entre golpes, saques e expressões. Fotos marcadas com estrela nunca são apagadas.", "During the session the app keeps only the sharpest photo of each burst, deletes the blurry ones and keeps the best, mixing shots, serves and expressions. Starred photos are never deleted.", "Durante la sesión la app se queda solo con la foto más nítida de cada ráfaga, borra las movidas y conserva las mejores, variando entre golpes, saques y expresiones. Las fotos marcadas con estrella nunca se borran."),
 ("hud_panel", "Painel de indicadores", "Score panel", "Panel de indicadores"),
 ("skeleton", "Esqueleto e linhas dos terços", "Skeleton and rule-of-thirds lines", "Esqueleto y líneas de tercios"),
 ("screen", "Tela", "Screen", "Pantalla"),
 ("screen_footer", "O painel mostra as notas que o fotógrafo calcula (Total, Qualidade, Momento…). Ligue os dois para calibrar; desligue para usar a câmera limpa.", "The panel shows the scores the photographer calculates (Total, Quality, Moment…). Turn both on to calibrate; turn them off for a clean camera view.", "El panel muestra las notas que calcula el fotógrafo (Total, Calidad, Momento…). Activa los dos para calibrar; desactívalos para usar la cámara limpia."),
 ("calibration_mode", "Modo calibração (não fotografa)", "Calibration mode (takes no photos)", "Modo calibración (no hace fotos)"),
 ("calibration_footer", "Na calibração o app só pisca a tela onde teria disparado. Use para ajustar a exigência antes de gastar memória.", "In calibration the app only flashes the screen where it would have fired. Use it to tune the standard before using up storage.", "En calibración la app solo hace parpadear la pantalla donde habría disparado. Úsalo para ajustar la exigencia antes de gastar memoria."),
 ("no_player", "SEM JOGADOR", "NO PLAYER", "SIN JUGADOR"),
 ("total", "Total", "Total", "Total"),
 ("quality", "Qualidade", "Quality", "Calidad"),
 ("moment", "Momento", "Moment", "Momento"),
 ("composition", "Composição", "Composition", "Composición"),
 ("full_body", "Corpo inteiro", "Full body", "Cuerpo entero"),
 ("size", "Tamanho", "Size", "Tamaño"),
 ("face", "Rosto", "Face", "Cara"),
 ("extension", "Extensão", "Extension", "Extensión"),
 ("wrist_speed", "Vel. punho", "Wrist speed", "Vel. muñeca"),
 ("serve", "Saque", "Serve", "Saque"),
 ("blur_risk", "Risco borrão", "Blur risk", "Desenfoque"),
 ("hud_exposure", "1/%1$d s · ISO %2$d", "1/%1$d s · ISO %2$d", "1/%1$d s · ISO %2$d"),
 ("hud_exposure_auto", "Exposição automática · ISO %d", "Auto exposure · ISO %d", "Exposición automática · ISO %d"),
 ("cat_acao", "Golpe", "Shot", "Golpe"),
 ("cat_saque", "Saque", "Serve", "Saque"),
 ("cat_movimento", "Deslocamento", "Movement", "Desplazamiento"),
 ("cat_expressao", "Expressão", "Expression", "Expresión"),
 ("cat_geral", "Geral", "General", "General"),
 ("paywall_reached", "Você chegou às %d fotos grátis desta sessão. As fotos já tiradas continuam na galeria.", "You've reached the %d free photos for this session. Photos you've already taken stay in the gallery.", "Llegaste a las %d fotos gratis de esta sesión. Las fotos que ya tomaste siguen en la galería."),
 ("benefit_unlimited", "Fotos sem limite em todas as sessões", "Unlimited photos in every session", "Fotos sin límite en todas las sesiones"),
 ("benefit_once", "Pagamento único: sem mensalidade", "One-time payment: no subscription", "Pago único: sin suscripción"),
 ("benefit_account", "Vale para seus aparelhos com a mesma Conta Google", "Works on your devices with the same Google Account", "Vale para tus dispositivos con la misma cuenta de Google"),
 ("unlock_for", "Liberar por %s", "Unlock for %s", "Desbloquear por %s"),
 ("paywall_footer", "Sem a compra, cada sessão guarda até %d fotos.", "Without the purchase, each session keeps up to %d photos.", "Sin la compra, cada sesión guarda hasta %d fotos."),
 ("not_now", "Agora não", "Not now", "Ahora no"),
 ("store_no_response", "A Google Play não respondeu. Tente de novo em instantes.", "Google Play didn't respond. Try again in a moment.", "Google Play no respondió. Inténtalo de nuevo en unos instantes."),
 ("store_pending", "A compra está aguardando aprovação.", "The purchase is waiting for approval.", "La compra está esperando aprobación."),
 ("store_not_completed", "A compra não foi concluída. Tente de novo.", "The purchase wasn't completed. Try again.", "La compra no se completó. Inténtalo de nuevo."),
 ("store_none_found", "Nenhuma compra encontrada para esta Conta Google.", "No purchase found for this Google Account.", "No se encontró ninguna compra para esta cuenta de Google."),
 ("tagline", "Seu fotógrafo na quadra", "Your photographer on the court", "Tu fotógrafo en la cancha"),
 ("no_photos", "Nenhuma foto ainda", "No photos yet", "Todavía no hay fotos"),
 ("no_photos_hint", "Inicie uma sessão e deixe o fotógrafo trabalhar.", "Start a session and let the photographer do the work.", "Empieza una sesión y deja que el fotógrafo trabaje."),
 ("close", "Fechar", "Close", "Cerrar"),
 ("deselect", "Desmarcar", "Deselect all", "Desmarcar"),
 ("select_all", "Todos", "Select all", "Todos"),
 ("bursts", "Rajadas", "Bursts", "Ráfagas"),
 ("select", "Selecionar", "Select", "Seleccionar"),
 ("tap_to_select", "Toque para selecionar", "Tap to select", "Toca para seleccionar"),
 ("n_selected", "%d selecionado(s)", "%d selected", "%d seleccionado(s)"),
 ("delete", "Apagar", "Delete", "Borrar"),
 ("delete_selected_title", "Apagar %d item(ns) do app?", "Delete %d item(s) from the app?", "¿Borrar %d elemento(s) de la app?"),
 ("delete_selected_msg", "Não pode ser desfeito. O que já foi salvo na galeria do aparelho não é afetado.", "This can't be undone. Anything already saved to your phone's gallery isn't affected.", "No se puede deshacer. Lo que ya se guardó en la galería del teléfono no se ve afectado."),
 ("delete_all_title", "Apagar todas as fotos do app?", "Delete all photos from the app?", "¿Borrar todas las fotos de la app?"),
 ("delete_all", "Apagar tudo", "Delete all", "Borrar todo"),
 ("delete_all_msg", "Fotos com estrela são mantidas. As já salvas na galeria do aparelho não são afetadas.", "Starred photos are kept. Photos already saved to your phone's gallery aren't affected.", "Las fotos con estrella se conservan. Las que ya se guardaron en la galería del teléfono no se ven afectadas."),
 ("cancel", "Cancelar", "Cancel", "Cancelar"),
 ("ok", "OK", "OK", "OK"),
 ("photo_unavailable", "Foto indisponível", "Photo unavailable", "Foto no disponible"),
 ("back", "Voltar", "Back", "Volver"),
 ("position", "%1$d de %2$d · %3$s", "%1$d of %2$d · %3$s", "%1$d de %2$d · %3$s"),
 ("score_line", "Nota %1$d · %2$s", "Score %1$d · %2$s", "Nota %1$d · %2$s"),
 ("saving", "Salvando…", "Saving…", "Guardando…"),
 ("original_saved", "Original salva na galeria ✓", "Original saved to the gallery ✓", "Original guardada en la galería ✓"),
 ("save_failed", "Não foi possível salvar.", "Couldn't save.", "No se pudo guardar."),
 ("save_original", "Salvar original", "Save original", "Guardar original"),
 ("crop_45", "Recortar 4:5", "Crop 4:5", "Recortar 4:5"),
 ("share", "Compartilhar", "Share", "Compartir"),
 ("favorite", "Favorita", "Favorite", "Favorita"),
 ("crop_title", "Recorte 4:5", "4:5 crop", "Recorte 4:5"),
 ("crop_hint", "Arraste para posicionar. Use dois dedos para aproximar ou afastar. O que está dentro da moldura é o que será salvo.", "Drag to position. Use two fingers to zoom in or out. What's inside the frame is what gets saved.", "Arrastra para posicionar. Usa dos dedos para acercar o alejar. Lo que queda dentro del marco es lo que se guarda."),
 ("crop_output", "Saída: %1$d×%2$d px (%3$s MP)", "Output: %1$d×%2$d px (%3$s MP)", "Salida: %1$d×%2$d px (%3$s MP)"),
 ("crop_low", "Abaixo de 1080 px de largura (ideal do Instagram). Afaste com a pinça para ganhar resolução.", "Under 1080 px wide (Instagram's ideal). Pinch to zoom out and gain resolution.", "Menos de 1080 px de ancho (lo ideal para Instagram). Aleja con los dedos para ganar resolución."),
 ("crop_original", "Foto original: %1$d×%2$d", "Original photo: %1$d×%2$d", "Foto original: %1$d×%2$d"),
 ("save_crop", "Salvar recorte", "Save crop", "Guardar recorte"),
 ("back_to_suggestion", "Voltar à sugestão", "Back to suggestion", "Volver a la sugerencia"),
 ("open_failed", "Não foi possível abrir a foto.", "Couldn't open the photo.", "No se pudo abrir la foto."),
 ("crop_saved", "Recorte salvo na galeria ✓", "Crop saved to the gallery ✓", "Recorte guardado en la galería ✓"),
]
P = [
 ("status_shooting", ("Fotografando\n%d disparo", "Fotografando\n%d disparos"), ("Shooting\n%d shot", "Shooting\n%d shots"), ("Fotografiando\n%d disparo", "Fotografiando\n%d disparos")),
 ("status_calibrating", ("Calibração\n%d disparo", "Calibração\n%d disparos"), ("Calibrating\n%d shot", "Calibrating\n%d shots"), ("Calibración\n%d disparo", "Calibración\n%d disparos")),
]
def esc(t):
    t = t.replace("&","&amp;").replace("<","&lt;").replace(">","&gt;").replace("'", "\\'").replace('"','\\"').replace("\n","\\n")
    if t[:1] in "@?": t = "\\"+t
    return t
root = sys.argv[1]
for col, d in [(1,"values-pt"),(2,"values"),(3,"values-es")]:
    os.makedirs(os.path.join(root,d), exist_ok=True)
    out = ['<?xml version="1.0" encoding="utf-8"?>','<!-- Gerado a partir de android/scripts/gen_strings.py: edite lá. -->','<resources>']
    for row in S:
        extra = ' translatable="false"' if row[0]=="app_name" and d=="values" else ''
        if row[0]=="app_name" and d!="values": continue
        out.append(f'    <string name="{row[0]}"{extra}>{esc(row[col])}</string>')
    for row in P:
        one, other = row[col]
        out.append(f'    <plurals name="{row[0]}">')
        out.append(f'        <item quantity="one">{esc(one)}</item>')
        if d != "values": out.append(f'        <item quantity="many">{esc(other)}</item>')
        out.append(f'        <item quantity="other">{esc(other)}</item>')
        out.append('    </plurals>')
    out.append('</resources>')
    open(os.path.join(root,d,"strings.xml"),"w").write("\n".join(out)+"\n")
print("ok", len(S), len(P))
