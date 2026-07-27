import panel as pn
import json
import os

pn.extension()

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

# CAMPOS DEL FORMULARIO
input_codigo = pn.widgets.TextInput(name="Código del Examen (Ej: EXAM303)", value="")
input_nombre = pn.widgets.TextInput(name="Nombre Descriptivo (Ej: Examen de Admisión)", value="")
input_url = pn.widgets.TextInput(name="URL de la Evaluación", value="")
input_pin = pn.widgets.TextInput(name="PIN de Salida del Docente", value="")

# NUEVO CAMPO AGREGADO:
input_reingreso = pn.widgets.TextInput(
    name="Clave de Reingreso (Para desbloqueo tras 5 faltas)", 
    placeholder="Si se deja vacío, usará el PIN de Salida", 
    value=""
)

chk_calc = pn.widgets.Checkbox(name="Habilitar Calculadora Científica para este examen", value=False)
btn_guardar = pn.widgets.Button(name="Guardar Cambios", button_type="primary")
alert_box = pn.pane.Markdown("")

def ejecutar_guardado(event):
    codigo = input_codigo.value.strip().upper()
    nombre = input_nombre.value.strip()
    url = input_url.value.strip()
    pin = input_pin.value.strip()
    reingreso = input_reingreso.value.strip()
    calc = chk_calc.value

    if not codigo or not nombre or not url or not pin:
        alert_box.object = "⚠️ **Por favor completa los campos obligatorios (Código, Nombre, URL y PIN).**"
        return

    # Si no ingresa clave de reingreso, asigna por defecto el PIN de Salida
    clave_final = reingreso if reingreso else pin

    db = cargar_datos()
    db[codigo] = {
        "nombre": nombre,
        "url": url,
        "pin_salida": pin,
        "clave_reingreso": clave_final,
        "permitir_calculadora": calc
    }

    guardar_datos(db)
    
    # Limpiar inputs
    input_codigo.value = ""
    input_nombre.value = ""
    input_url.value = ""
    input_pin.value = ""
    input_reingreso.value = ""
    chk_calc.value = False
    
    alert_box.object = f"✅ **Examen '{codigo}' guardado con éxito.**"

btn_guardar.on_click(ejecutar_guardado)

# ESTRUCTURA DE LA INTERFAZ
form_card = pn.Card(
    input_codigo,
    input_nombre,
    input_url,
    input_pin,
    input_reingreso,  # <-- Se inserta aquí el nuevo campo
    chk_calc,
    pn.Spacer(height=10),
    btn_guardar,
    alert_box,
    title="➕ Agregar / ✏️ Modificar Examen",
    collapsible=False
)

layout = pn.Column(form_card, width=600)
layout.servable()
