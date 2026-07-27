import streamlit as st
import json
import os

JSON_FILE = "examenes.json"

def cargar_datos():
    if not os.path.exists(JSON_FILE):
        return {}
    try:
        with open(JSON_FILE, "r", encoding="utf-8") as f:
            return json.load(f)
    except Exception:
        return {}

def guardar_datos(datos):
    with open(JSON_FILE, "w", encoding="utf-8") as f:
        json.dump(datos, f, ensure_ascii=False, indent=2)

st.set_page_config(page_title="Control de Exámenes", page_icon="🔒", layout="centered")

st.title("🎛️ Panel de Control - Sistema de Exámenes")
st.markdown("Gestiona los códigos, URLs, PINs y Claves de Reingreso.")
st.divider()

db_examenes = cargar_datos()

# MOSTRAR EXÁMENES EXISTENTES
if db_examenes:
    st.markdown("### 📋 Exámenes Activos")
    for codigo, info in list(db_examenes.items()):
        with st.expander(f"🔹 {codigo} - {info.get('nombre', 'Sin Nombre')}"):
            st.write(f"**URL de Evaluación:** {info.get('url', '')}")
            st.write(f"**PIN de Cierre Docente:** `{info.get('pin_salida', 'N/A')}`")
            st.write(f"**Clave de Reingreso:** `{info.get('clave_reingreso', info.get('pin_salida', 'N/A'))}`")
            st.write(f"**Calculadora:** {'Habilitada 🧮' if info.get('permitir_calculadora') else 'Deshabilitada ❌'}")
            
            if st.button(f"🗑️ Eliminar {codigo}", key=f"del_{codigo}"):
                del db_examenes[codigo]
                guardar_datos(db_examenes)
                st.rerun()

st.divider()

# FORMULARIO PARA AGREGAR / MODIFICAR
st.markdown("### ➕ Agregar / ✏️ Modificar Examen")

with st.form("formulario_examen", clear_on_submit=True):
    nuevo_codigo = st.text_input("Código del Examen (Ej: EXAM303)").strip().upper()
    nuevo_nombre = st.text_input("Nombre Descriptivo (Ej: Examen de Admisión)")
    nueva_url = st.text_input("URL de la Evaluación")
    nuevo_pin = st.text_input("PIN de Salida del Docente")
    
    # NUEVO CAMPO SOLICITADO
    nueva_clave_reingreso = st.text_input(
        "Clave de Reingreso (Para desbloqueo tras 5 faltas)", 
        placeholder="Si se deja vacío, usará el PIN de Salida"
    )
    
    permitir_calc = st.checkbox("Habilitar Calculadora Científica para este examen", value=False)
    
    enviar = st.form_submit_button("Guardar Cambios")
    
    if enviar:
        if not nuevo_codigo or not nuevo_nombre or not nueva_url or not nuevo_pin:
            st.warning("⚠️ Por favor rellena al menos Código, Nombre, URL y PIN de Salida.")
        else:
            clave_final = nueva_clave_reingreso.strip() if nueva_clave_reingreso.strip() else nuevo_pin.strip()
            
            db_examenes[nuevo_codigo] = {
                "nombre": nuevo_nombre.strip(),
                "url": nueva_url.strip(),
                "pin_salida": nuevo_pin.strip(),
                "clave_reingreso": clave_final,
                "permitir_calculadora": permitir_calc
            }
            
            guardar_datos(db_examenes)
            st.success(f"🚀 ¡Examen {nuevo_codigo} guardado con éxito!")
            st.rerun()
