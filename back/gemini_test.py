import os

from dotenv import load_dotenv
from google import genai

load_dotenv()

api_key = os.getenv("GEMINI_API_KEY")

if not api_key:
    print("GEMINI_API_KEY bulunamadı. .env dosyasını kontrol et.")
else:
    try:
        client = genai.Client(api_key=api_key)
        yanit = client.models.generate_content(
            model="gemini-3.5-flash-lite",
            contents="Türkçe olarak sadece 'Bağlantı başarılı' yaz."
        )
        print(yanit.text)
    except Exception as hata:
        print("İstek sırasında hata oluştu:", hata)