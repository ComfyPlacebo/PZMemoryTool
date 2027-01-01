package se.krka.kahlua.integration.annotations;

import java.lang.annotation.ElementType;
import java.lang.annotation.Retention;
import java.lang.annotation.RetentionPolicy;
import java.lang.annotation.Target;

/**
 * Compile-time stand-in for the game's own annotation (projectzomboid.jar), which is built for
 * Java 25. Only used so the mod compiles with an older JDK; it is NOT put in the mod's jar, so
 * at run time the game's real annotation is used.
 */
@Retention(RetentionPolicy.RUNTIME)
@Target(ElementType.METHOD)
public @interface LuaMethod {
    String name() default "";
    boolean global() default false;
}
