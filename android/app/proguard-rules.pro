# Firebase discovers Auth, Analytics and Installations registrars from manifest
# metadata. R8 full mode must also retain their reflective no-arg constructors.
-keep class * implements com.google.firebase.components.ComponentRegistrar {
    public <init>();
}
